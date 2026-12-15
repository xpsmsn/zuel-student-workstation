package com.luxiaonan.counselorworkstation;

import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.util.Log;

import java.util.Map;

import ohos.ace.adapter.capability.bridge.BridgeManager;
import ohos.ace.adapter.capability.bridge.BridgePlugin;
import ohos.ace.adapter.capability.bridge.MethodData;

/**
 * ArkTS 侧 common/Platform.ets 的原生对端。
 * 鸿蒙专有 API（粘贴板、openLink、startAbility）在安卓上由这里兜底：
 *   copyText {text}   复制到系统剪贴板
 *   openUrl  {url}    用外部应用打开链接
 *   dial     {number} 打开系统拨号盘（ACTION_DIAL，不需要拨号权限）
 */
public class WorkstationBridge extends BridgePlugin {
    private static final String TAG = "WorkstationBridge";
    private final Context context;

    public WorkstationBridge(Context context, String name, BridgeManager bridgeManager) {
        super(context, name, bridgeManager);
        this.context = context.getApplicationContext();
    }

    @Override
    protected Object jsCallMethod(Object data, MethodData methodData) {
        String method = methodData.getMethodName();
        Object[] params = methodData.getMethodParameter();
        String arg = firstString(params);
        Log.i(TAG, "call " + method);
        if ("copyText".equals(method)) {
            ClipboardManager cm = (ClipboardManager) context.getSystemService(Context.CLIPBOARD_SERVICE);
            cm.setPrimaryClip(ClipData.newPlainText("workstation", arg));
            return "ok";
        }
        if ("openUrl".equals(method)) {
            Intent intent = new Intent(Intent.ACTION_VIEW, Uri.parse(arg));
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            context.startActivity(intent);
            return "ok";
        }
        if ("dial".equals(method)) {
            Intent intent = new Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + arg));
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            context.startActivity(intent);
            return "ok";
        }
        throw new IllegalArgumentException("unknown method: " + method);
    }

    // 参数是 ArkTS 传来的 Record<string, string>，取第一个值
    private static String firstString(Object[] params) {
        if (params == null || params.length == 0 || params[0] == null) {
            return "";
        }
        Object p = params[0];
        if (p instanceof Map) {
            for (Object v : ((Map<?, ?>) p).values()) {
                return v == null ? "" : v.toString();
            }
            return "";
        }
        return p.toString();
    }
}