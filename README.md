# 锁机时间管理

一款 HarmonyOS（ArkTS / ArkUI）专注与时间管理应用：锁机时段 + 白名单时段 + 每月退出额度 + 健康步数奖励。

> 方案背景：市面上的专注软件在锁机期间无法临时放行某个带娱乐性质的应用。本项目在锁机时段内支持配置“白名单时段”——到点自动放行指定应用，时段结束自动恢复拦截，无需提前退出锁机。

## 功能

- **锁机时段**：自定义起止时间与重复日期（支持跨零点），锁机期间拦截白名单以外的应用（基于系统 Screen Time Guard Kit / 健康使用设备）。
- **白名单时段**：锁机期间为指定应用设置临时放行时段。应用会把锁机时段按白名单时段边界自动切分成多条守护策略。
- **锁机基础白名单**：锁机期间始终允许使用的应用。
- **每月退出上限**：可设置每月允许提前退出锁机的次数（1–10），按自然月统计，次月自动重置；支持用健康步数兑换额外退出额度（每天 1 次、每月最多 3 次）。
- **健康设备联动**：通过 Health Service Kit 读取今日步数（仅授权后本地读取，不上传）。
- **防卸载保护**：授权时开启 `isSupportAppUninstall: false`，锁机策略生效期间无法在设置中卸载本应用，停止锁机后可正常卸载。

## 界面

| 锁机 | 白名单时段 | 健康设备 |
| --- | --- | --- |
| ![锁机](screenshots/agc_16x9_01_lock.png) | ![白名单时段](screenshots/agc_16x9_02_window.png) | ![健康设备](screenshots/agc_16x9_03_health.png) |

## 权限与系统能力说明

- `ohos.permission.MANAGE_SCREEN_TIME_GUARD`：Screen Time Guard Kit 的**受限 ACL 权限**，用于锁机拦截与防卸载保护。该权限仅面向企业开发者开放申请（AGC → 开发与服务 → 项目设置 → ACL 权限），且应用需属于时间/效率/习惯/教育/亲子等相关类目。**没有该权限时，锁机拦截与防卸载不会生效，其余本地功能可正常使用。**
- 运动健康数据读取：需在 AGC 申请「运动健康服务」并在 `entry/src/main/module.json5` 中配置 `client_id`；未开通时「连接健康设备」会给出失败提示，不影响其他功能。
- 防卸载/系统守护仅对 Screen Time Guard Kit 可管控的应用生效，电话、时钟、联系人、设置等系统基础应用由系统豁免，无法被第三方应用拦截。

## 自行构建 / 侧载

需要 DevEco Studio（API 24+，本项目 targetSdkVersion 26.0.1）。

1. 用 DevEco Studio 打开本工程，等待 Sync 完成。
2. 在 `build-profile.json5` 中配置自己的签名（File → Project Structure → Signing Configs，或自动签名）。
3. 连接设备后直接运行，或执行：
   ```bash
   devecocli build
   devecocli run --skip-build
   ```
4. 如需使用自己的 AGC 应用：把 `AppScope/app.json5` 的 `bundleName` 改成自己的包名，并把 `entry/src/main/module.json5` 中的 `client_id` 换成自己的。

## 项目结构

```
entry/src/main/ets/
├── common/Theme.ets              主题色与时间格式化
├── components/DayChips.ets       星期选择组件
├── model/TimeModels.ets          数据模型与常量
├── pages/Index.ets               主界面（锁机 / 白名单时段 / 健康设备）
├── service/
│   ├── GuardHelper.ets           Screen Time Guard Kit 封装
│   ├── HealthHelper.ets          Health Service Kit 封装
│   ├── LockStrategyBuilder.ets   锁机时段切分策略算法
│   ├── QuotaLogic.ets            退出额度 / 健康奖励纯逻辑
│   └── TimeStore.ets             Preferences 本地持久化
└── entryability/                 应用入口
entry/src/test/LocalUnit.test.ets 本地单元测试（12 个用例）
```

## 测试

```bash
hvigorw --mode module -p module=entry@default -p product=default test
```
