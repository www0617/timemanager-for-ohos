import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AllowWindow,
  HealthSnapshot,
  LockPlan,
  MAX_BONUS_PER_MONTH,
  MAX_EXIT_LIMIT,
  MIN_EXIT_LIMIT,
  QuotaState
} from '../model/TimeModels';

const TAG: string = 'TimeStore';
const STORE_NAME: string = 'time_manager_store';
const KEY_LOCK: string = 'lock_plan';
const KEY_WINDOWS: string = 'allow_windows';
const KEY_QUOTA: string = 'quota_state';
const KEY_HEALTH: string = 'health_state';
const KEY_RUNNING: string = 'lock_running';

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

export function currentMonthKey(): string {
  const now: Date = new Date();
  return `${now.getFullYear()}-${pad2(now.getMonth() + 1)}`;
}

export function currentDateKey(): string {
  const now: Date = new Date();
  return `${now.getFullYear()}-${pad2(now.getMonth() + 1)}-${pad2(now.getDate())}`;
}

export class TimeStore {
  private static store: preferences.Preferences | null = null;

  static async init(context: common.UIAbilityContext): Promise<void> {
    if (TimeStore.store !== null) {
      return;
    }
    try {
      TimeStore.store = await preferences.getPreferences(context, STORE_NAME);
    } catch (error) {
      hilog.error(0x0000, TAG, 'init store failed: %{public}s', JSON.stringify(error));
    }
  }

  private static readRaw(key: string, defValue: string): string {
    if (TimeStore.store === null) {
      return defValue;
    }
    try {
      const value: preferences.ValueType = TimeStore.store.getSync(key, defValue);
      return typeof value === 'string' ? value : defValue;
    } catch (error) {
      hilog.error(0x0000, TAG, 'read %{public}s failed: %{public}s', key, JSON.stringify(error));
      return defValue;
    }
  }

  static async writeRaw(key: string, value: string): Promise<void> {
    if (TimeStore.store === null) {
      return;
    }
    try {
      TimeStore.store.putSync(key, value);
      await TimeStore.store.flush();
    } catch (error) {
      hilog.error(0x0000, TAG, 'write %{public}s failed: %{public}s', key, JSON.stringify(error));
    }
  }

  static loadLockPlan(): LockPlan {
    const fallback: LockPlan = {
      enabled: true,
      startTime: '19:00',
      endTime: '22:00',
      days: [1, 2, 3, 4, 5, 6, 7],
      whitelistTokens: []
    };
    const raw: string = TimeStore.readRaw(KEY_LOCK, '');
    if (raw.length === 0) {
      return fallback;
    }
    try {
      const parsed: LockPlan = JSON.parse(raw) as LockPlan;
      const days: number[] = [];
      if (Array.isArray(parsed.days)) {
        for (let i = 0; i < parsed.days.length; i++) {
          const d: number = Number(parsed.days[i]);
          if (d >= 1 && d <= 7 && days.indexOf(d) < 0) {
            days.push(d);
          }
        }
      }
      const tokens: string[] = [];
      if (Array.isArray(parsed.whitelistTokens)) {
        for (let i = 0; i < parsed.whitelistTokens.length; i++) {
          const t: string = String(parsed.whitelistTokens[i]);
          if (t.length > 0 && tokens.indexOf(t) < 0) {
            tokens.push(t);
          }
        }
      }
      return {
        enabled: parsed.enabled === true,
        startTime: typeof parsed.startTime === 'string' ? parsed.startTime : fallback.startTime,
        endTime: typeof parsed.endTime === 'string' ? parsed.endTime : fallback.endTime,
        days: days,
        whitelistTokens: tokens
      };
    } catch (error) {
      return fallback;
    }
  }

  static async saveLockPlan(plan: LockPlan): Promise<void> {
    await TimeStore.writeRaw(KEY_LOCK, JSON.stringify(plan));
  }

  static loadWindows(): AllowWindow[] {
    const raw: string = TimeStore.readRaw(KEY_WINDOWS, '');
    if (raw.length === 0) {
      return [];
    }
    const result: AllowWindow[] = [];
    try {
      const parsed: AllowWindow[] = JSON.parse(raw) as AllowWindow[];
      if (!Array.isArray(parsed)) {
        return result;
      }
      for (let i = 0; i < parsed.length; i++) {
        const item: AllowWindow = parsed[i];
        if (item === null || item === undefined || typeof item.id !== 'string') {
          continue;
        }
        const days: number[] = [];
        if (Array.isArray(item.days)) {
          for (let k = 0; k < item.days.length; k++) {
            const d: number = Number(item.days[k]);
            if (d >= 1 && d <= 7 && days.indexOf(d) < 0) {
              days.push(d);
            }
          }
        }
        const tokens: string[] = [];
        if (Array.isArray(item.appTokens)) {
          for (let k = 0; k < item.appTokens.length; k++) {
            const t: string = String(item.appTokens[k]);
            if (t.length > 0 && tokens.indexOf(t) < 0) {
              tokens.push(t);
            }
          }
        }
        result.push({
          id: item.id,
          title: typeof item.title === 'string' && item.title.length > 0 ? item.title : '白名单时段',
          appTokens: tokens,
          startTime: typeof item.startTime === 'string' ? item.startTime : '12:00',
          endTime: typeof item.endTime === 'string' ? item.endTime : '12:30',
          days: days,
          enabled: item.enabled === true
        });
      }
      return result;
    } catch (error) {
      return result;
    }
  }

  static async saveWindows(windows: AllowWindow[]): Promise<void> {
    await TimeStore.writeRaw(KEY_WINDOWS, JSON.stringify(windows));
  }

  static loadQuota(): QuotaState {
    const month: string = currentMonthKey();
    const fallback: QuotaState = {
      month: month,
      exitLimit: 3,
      usedExits: 0,
      bonusExits: 0,
      lastBonusDate: ''
    };
    const raw: string = TimeStore.readRaw(KEY_QUOTA, '');
    if (raw.length === 0) {
      return fallback;
    }
    try {
      const parsed: QuotaState = JSON.parse(raw) as QuotaState;
      let limit: number = Number(parsed.exitLimit);
      if (isNaN(limit)) {
        limit = fallback.exitLimit;
      }
      limit = Math.max(MIN_EXIT_LIMIT, Math.min(MAX_EXIT_LIMIT, Math.floor(limit)));
      let used: number = Number(parsed.usedExits);
      if (isNaN(used) || used < 0) {
        used = 0;
      }
      let bonus: number = Number(parsed.bonusExits);
      if (isNaN(bonus) || bonus < 0) {
        bonus = 0;
      }
      bonus = Math.min(MAX_BONUS_PER_MONTH, Math.floor(bonus));
      const storedMonth: string = typeof parsed.month === 'string' ? parsed.month : month;
      if (storedMonth !== month) {
        return {
          month: month,
          exitLimit: limit,
          usedExits: 0,
          bonusExits: 0,
          lastBonusDate: ''
        };
      }
      return {
        month: month,
        exitLimit: limit,
        usedExits: Math.floor(used),
        bonusExits: bonus,
        lastBonusDate: typeof parsed.lastBonusDate === 'string' ? parsed.lastBonusDate : ''
      };
    } catch (error) {
      return fallback;
    }
  }

  static async saveQuota(quota: QuotaState): Promise<void> {
    await TimeStore.writeRaw(KEY_QUOTA, JSON.stringify(quota));
  }

  static loadHealth(): HealthSnapshot {
    const fallback: HealthSnapshot = {
      connected: false,
      todaySteps: 0,
      stepGoal: 6000,
      lastSyncDate: '',
      lastSyncTime: 0
    };
    const raw: string = TimeStore.readRaw(KEY_HEALTH, '');
    if (raw.length === 0) {
      return fallback;
    }
    try {
      const parsed: HealthSnapshot = JSON.parse(raw) as HealthSnapshot;
      let goal: number = Number(parsed.stepGoal);
      if (isNaN(goal) || goal < 1000) {
        goal = fallback.stepGoal;
      }
      let steps: number = Number(parsed.todaySteps);
      if (isNaN(steps) || steps < 0) {
        steps = 0;
      }
      const syncDate: string = typeof parsed.lastSyncDate === 'string' ? parsed.lastSyncDate : '';
      const today: string = currentDateKey();
      return {
        connected: parsed.connected === true,
        todaySteps: syncDate === today ? Math.floor(steps) : 0,
        stepGoal: Math.floor(goal),
        lastSyncDate: syncDate,
        lastSyncTime: Number(parsed.lastSyncTime) || 0
      };
    } catch (error) {
      return fallback;
    }
  }

  static async saveHealth(snapshot: HealthSnapshot): Promise<void> {
    await TimeStore.writeRaw(KEY_HEALTH, JSON.stringify(snapshot));
  }

  static loadLockRunning(): boolean {
    return TimeStore.readRaw(KEY_RUNNING, '0') === '1';
  }

  static async saveLockRunning(running: boolean): Promise<void> {
    await TimeStore.writeRaw(KEY_RUNNING, running ? '1' : '0');
  }
}
