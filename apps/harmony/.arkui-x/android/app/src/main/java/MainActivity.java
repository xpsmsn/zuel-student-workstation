package com.luxiaonan.counselorworkstation;

import android.os.Bundle;
import android.util.Log;

import ohos.stage.ability.adapter.StageActivity;


/**
 * Example ace activity class, which will load ArkUI-X ability instance.
 * StageActivity is provided by ArkUI-X
 * @see <a href=
 * "https://gitee.com/arkui-crossplatform/doc/blob/master/contribute/tutorial/how-to-build-Android-app.md">
 * to build android library</a>
 */
public class MainActivity extends StageActivity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        Log.i("Workstation", "MainActivity");
        // 注册原生桥接：剪贴板 / 打开链接 / 拨号（ArkTS 侧见 common/Platform.ets）
        new WorkstationBridge(this, "WorkstationBridge", getBridgeManager());
        setInstanceName("com.luxiaonan.counselorworkstation:entry:EntryAbility:");
        super.onCreate(savedInstanceState);
    }
}
