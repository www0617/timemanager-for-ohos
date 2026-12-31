export interface AllowWindow {
  id: string;
  title: string;
  appTokens: string[];
  startTime: string;
  endTime: string;
  days: number[];
  enabled: boolean;
}

export interface LockPlan {
  enabled: boolean;
  startTime: string;
  endTime: string;
  days: number[];
  whitelistTokens: string[];
}

export interface QuotaState {
  month: string;
  exitLimit: number;
  usedExits: number;
  bonusExits: number;
  lastBonusDate: string;
}

export interface HealthSnapshot {
  connected: boolean;
  todaySteps: number;
  stepGoal: number;
  lastSyncDate: string;
  lastSyncTime: number;
}

export interface StrategySegment {
  name: string;
  startTime: string;
  endTime: string;
  days: number[];
  appTokens: string[];
}

export interface WindowDraft {
  title: string;
  appTokens: string[];
  startTime: string;
  endTime: string;
  days: number[];
}

export const MAX_BONUS_PER_MONTH: number = 3;
export const MAX_EXIT_LIMIT: number = 10;
export const MIN_EXIT_LIMIT: number = 1;
