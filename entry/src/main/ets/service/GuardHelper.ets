import { guardService, appPicker } from '@kit.ScreenTimeGuardKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AllowWindow, LockPlan, StrategySegment } from '../model/TimeModels';
import { buildSegments } from './LockStrategyBuilder';

const TAG: string = 'GuardHelper';
const STRATEGY_PREFIX: string = 'tm_lock_';

export class GuardHelper {
  static isSupported(): boolean {
    return canIUse('SystemCapability.ScreenTimeGuard.GuardService');
  }

  static async getAuthStatus(): Promise<guardService.AuthStatus> {
    if (!GuardHelper.isSupported()) {
      return guardService.AuthStatus.AUTH_INIT;
    }
    try {
      return await guardService.getUserAuthStatus();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(0x0000, TAG, 'getUserAuthStatus failed: %{public}d %{public}s', err.code, err.message);
      return guardService.AuthStatus.AUTH_INIT;
    }
  }

  static async requestAuth(context: common.UIAbilityContext): Promise<string> {
    if (!GuardHelper.isSupported()) {
      return '当前设备不支持屏幕时间守护能力';
    }
    try {
      const config: guardService.AppConfig = { isSupportAppUninstall: false };
      await guardService.requestUserAuth(context, config);
      return '已获得授权并开启防卸载保护：锁机策略生效期间无法卸载本应用';
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.warn(0x0000, TAG, 'requestUserAuth with appConfig failed: %{public}d %{public}s', err.code, err.message);
    }
    try {
      await guardService.requestUserAuth(context);
      return '已获得健康使用设备授权（当前系统版本不支持防卸载保护）';
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(0x0000, TAG, 'requestUserAuth failed: %{public}d %{public}s', err.code, err.message);
      return `授权失败（${err.code}）：${err.message}`;
    }
  }

  static async pickApps(context: common.UIAbilityContext, currentTokens: string[]): Promise<string[]> {
    try {
      const selected: string[] = await appPicker.startAppPicker(context, { appTokens: currentTokens });
      return selected;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(0x0000, TAG, 'startAppPicker failed: %{public}d %{public}s', err.code, err.message);
      return currentTokens;
    }
  }

  static async removeManagedStrategies(): Promise<void> {
    let strategies: guardService.GuardStrategy[] = [];
    try {
      strategies = await guardService.queryGuardStrategies();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(0x0000, TAG, 'queryGuardStrategies failed: %{public}d %{public}s', err.code, err.message);
      return;
    }
    for (let i = 0; i < strategies.length; i++) {
      const name: string = strategies[i].name;
      if (name.indexOf(STRATEGY_PREFIX) !== 0) {
        continue;
      }
      try {
        await guardService.removeGuardStrategy(name);
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        hilog.warn(0x0000, TAG, 'remove %{public}s failed: %{public}d', name, err.code);
      }
    }
  }

  static async stopManagedStrategies(): Promise<number> {
    let stopped: number = 0;
    let strategies: guardService.GuardStrategy[] = [];
    try {
      strategies = await guardService.queryGuardStrategies();
    } catch (error) {
      return 0;
    }
    for (let i = 0; i < strategies.length; i++) {
      const name: string = strategies[i].name;
      if (name.indexOf(STRATEGY_PREFIX) !== 0) {
        continue;
      }
      try {
        await guardService.stopGuardStrategy(name);
        stopped++;
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        hilog.warn(0x0000, TAG, 'stop %{public}s failed: %{public}d', name, err.code);
      }
    }
    return stopped;
  }

  static countSegments(lock: LockPlan, windows: AllowWindow[]): number {
    return buildSegments(lock, windows).length;
  }

  static async applyPlan(lock: LockPlan, windows: AllowWindow[]): Promise<string> {
    if (!GuardHelper.isSupported()) {
      return '当前设备不支持屏幕时间守护，已在本应用内记录锁机状态';
    }
    const status: guardService.AuthStatus = await GuardHelper.getAuthStatus();
    if (status !== guardService.AuthStatus.AUTH_GRANTED) {
      return '尚未获得健康使用设备授权，请先点击“授权屏幕时间守护”';
    }
    const segments: StrategySegment[] = buildSegments(lock, windows);
    if (segments.length === 0) {
      return '请先设置有效的锁机时段和重复日期';
    }
    if (segments.length > 50) {
      return `策略过多（${segments.length} 条），请减少白名单时段数量`;
    }
    await GuardHelper.removeManagedStrategies();
    let started: number = 0;
    for (let i = 0; i < segments.length; i++) {
      const seg: StrategySegment = segments[i];
      const strategy: guardService.GuardStrategy = {
        name: seg.name,
        timeStrategy: {
          type: guardService.TimeStrategyType.START_END_TIME_TYPE,
          startTime: seg.startTime,
          endTime: seg.endTime,
          repeat: seg.days
        },
        appInfo: { appTokens: seg.appTokens },
        appRestrictionType: guardService.RestrictionType.TRUSTLIST_TYPE
      };
      try {
        await guardService.addGuardStrategy(strategy);
        await guardService.startGuardStrategy(seg.name);
        started++;
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        hilog.error(0x0000, TAG, 'apply %{public}s failed: %{public}d %{public}s', seg.name, err.code, err.message);
        return `应用策略失败（${err.code}）：${err.message}`;
      }
    }
    return `锁机已生效，共生成 ${started} 条守护策略`;
  }

  static async listManagedNames(): Promise<string[]> {
    const names: string[] = [];
    if (!GuardHelper.isSupported()) {
      return names;
    }
    try {
      const strategies: guardService.GuardStrategy[] = await guardService.queryGuardStrategies();
      for (let i = 0; i < strategies.length; i++) {
        if (strategies[i].name.indexOf(STRATEGY_PREFIX) === 0) {
          names.push(strategies[i].name);
        }
      }
    } catch (error) {
      return names;
    }
    return names;
  }
}
