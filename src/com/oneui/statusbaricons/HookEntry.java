package com.oneui.statusbaricons;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage;

public class HookEntry implements IXposedHookLoadPackage {
    private static final String TAG = "[StatusBarMoreIcons] ";
    private static final int MAX_ICONS = 25;

    @Override
    public void handleLoadPackage(XC_LoadPackage.LoadPackageParam lpparam) {
        if (!"com.android.systemui".equals(lpparam.packageName)) {
            return;
        }

        // 1. Raise NotificationIconContainerStatusBarViewModel.maxIcons (defaults to R.integer.max_notif_static_icons = 3)
        try {
            Class<?> vmClass = XposedHelpers.findClass(
                "com.android.systemui.statusbar.notification.icon.ui.viewmodel.NotificationIconContainerStatusBarViewModel",
                lpparam.classLoader
            );
            XposedBridge.hookAllConstructors(vmClass, new XC_MethodHook() {
                @Override
                protected void afterHookedMethod(MethodHookParam param) {
                    try {
                        XposedHelpers.setIntField(param.thisObject, "maxIcons", MAX_ICONS);
                        XposedBridge.log(TAG + "Set ViewModel.maxIcons=" + MAX_ICONS);
                    } catch (Throwable t) {
                        XposedBridge.log(TAG + "Failed setting ViewModel.maxIcons: " + t);
                    }
                }
            });
        } catch (Throwable t) {
            XposedBridge.log(TAG + "Failed hooking ViewModel: " + t);
        }

        // 2. Bypass Samsung's hardcoded 3-icon cap in NotificationIconContainer.calculateIconXTranslations
        //    while keeping simple_status_bar=0 ("Dot only", maxIconsArg == 0) intact
        //    and leaving AOD, shelf, and lockscreen containers untouched.
        try {
            Class<?> nicClass = XposedHelpers.findClass(
                "com.android.systemui.statusbar.phone.NotificationIconContainer",
                lpparam.classLoader
            );
            XposedHelpers.findAndHookMethod(
                nicClass,
                "shouldForceOverflow",
                int.class, float.class, int.class,
                new XC_MethodHook() {
                    @Override
                    protected void beforeHookedMethod(MethodHookParam param) {
                        try {
                            boolean onKeyguard = XposedHelpers.getBooleanField(param.thisObject, "mOnKeyguardStatusBar");
                            if (onKeyguard) return;

                            Object tagObj = XposedHelpers.getObjectField(param.thisObject, "mLogTag");
                            if (!(tagObj instanceof String)) return;
                            String logTag = (String) tagObj;
                            if (!logTag.startsWith("statusbar")) return;

                            int maxIconsArg = (Integer) param.args[2];
                            if (maxIconsArg > 0) {
                                param.setResult(Boolean.FALSE);
                            }
                        } catch (Throwable t) {
                            XposedBridge.log(TAG + "shouldForceOverflow hook error: " + t);
                        }
                    }
                }
            );
            XposedBridge.log(TAG + "Hooked NotificationIconContainer.shouldForceOverflow");
        } catch (Throwable t) {
            XposedBridge.log(TAG + "Failed hooking NotificationIconContainer: " + t);
        }
    }
}
