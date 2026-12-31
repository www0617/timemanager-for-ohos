import {
  HealthSnapshot,
  MAX_BONUS_PER_MONTH,
  MAX_EXIT_LIMIT,
  MIN_EXIT_LIMIT,
  QuotaState
} from '../model/TimeModels';

export function remainingExits(quota: QuotaState): number {
  const remaining: number = quota.exitLimit + quota.bonusExits - quota.usedExits;
  return remaining > 0 ? remaining : 0;
}

export function canClaimHealthBonus(health: HealthSnapshot, quota: QuotaState, today: string): boolean {
  if (!health.connected) {
    return false;
  }
  if (health.todaySteps < health.stepGoal) {
    return false;
  }
  if (health.lastSyncDate !== today) {
    return false;
  }
  if (quota.lastBonusDate === today) {
    return false;
  }
  return quota.bonusExits < MAX_BONUS_PER_MONTH;
}

export function clampExitLimit(value: number): number {
  if (value < MIN_EXIT_LIMIT) {
    return MIN_EXIT_LIMIT;
  }
  if (value > MAX_EXIT_LIMIT) {
    return MAX_EXIT_LIMIT;
  }
  return value;
}

export function withExitLimit(quota: QuotaState, delta: number, month: string): QuotaState {
  return {
    month: month,
    exitLimit: clampExitLimit(quota.exitLimit + delta),
    usedExits: quota.usedExits,
    bonusExits: quota.bonusExits,
    lastBonusDate: quota.lastBonusDate
  };
}

export function withConsumedExit(quota: QuotaState, month: string): QuotaState {
  return {
    month: month,
    exitLimit: quota.exitLimit,
    usedExits: quota.usedExits + 1,
    bonusExits: quota.bonusExits,
    lastBonusDate: quota.lastBonusDate
  };
}

export function withGrantedBonus(quota: QuotaState, month: string, today: string): QuotaState {
  return {
    month: month,
    exitLimit: quota.exitLimit,
    usedExits: quota.usedExits,
    bonusExits: quota.bonusExits + 1,
    lastBonusDate: today
  };
}

export function clampStepGoal(value: number): number {
  if (value < 1000) {
    return 1000;
  }
  if (value > 30000) {
    return 30000;
  }
  return value;
}

export function withStepGoal(health: HealthSnapshot, delta: number): HealthSnapshot {
  return {
    connected: health.connected,
    todaySteps: health.todaySteps,
    stepGoal: clampStepGoal(health.stepGoal + delta),
    lastSyncDate: health.lastSyncDate,
    lastSyncTime: health.lastSyncTime
  };
}

export function withSyncedSteps(health: HealthSnapshot, steps: number, today: string, now: number): HealthSnapshot {
  return {
    connected: true,
    todaySteps: steps,
    stepGoal: health.stepGoal,
    lastSyncDate: today,
    lastSyncTime: now
  };
}

export function withResetStaleSteps(health: HealthSnapshot, today: string): HealthSnapshot {
  if (health.lastSyncDate.length === 0 || health.lastSyncDate === today) {
    return health;
  }
  return {
    connected: health.connected,
    todaySteps: 0,
    stepGoal: health.stepGoal,
    lastSyncDate: health.lastSyncDate,
    lastSyncTime: health.lastSyncTime
  };
}
