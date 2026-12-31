import { describe, it, expect } from '@ohos/hypium';
import {
  buildSegments,
  daysToText,
  isLockActiveAt,
  isValidTime,
  minutesToTime,
  timeToMinutes
} from '../main/ets/service/LockStrategyBuilder';
import {
  canClaimHealthBonus,
  remainingExits,
  withConsumedExit,
  withExitLimit,
  withGrantedBonus,
  withStepGoal,
  withSyncedSteps
} from '../main/ets/service/QuotaLogic';
import {
  AllowWindow,
  HealthSnapshot,
  LockPlan,
  QuotaState,
  StrategySegment
} from '../main/ets/model/TimeModels';

function makeLock(start: string, end: string, days: number[], tokens: string[]): LockPlan {
  return {
    enabled: true,
    startTime: start,
    endTime: end,
    days: days,
    whitelistTokens: tokens
  };
}

function makeWindow(id: string, start: string, end: string, days: number[], tokens: string[]): AllowWindow {
  return {
    id: id,
    title: id,
    appTokens: tokens,
    startTime: start,
    endTime: end,
    days: days,
    enabled: true
  };
}

function findSegment(segments: StrategySegment[], start: string, end: string): StrategySegment | undefined {
  return segments.find((seg: StrategySegment): boolean => seg.startTime === start && seg.endTime === end);
}

export default function localUnitTest() {
  describe('LockStrategyBuilder', () => {
    it('parsesAndFormatsTime', 0, () => {
      expect(timeToMinutes('19:00')).assertEqual(1140);
      expect(timeToMinutes('00:00')).assertEqual(0);
      expect(timeToMinutes('23:59')).assertEqual(1439);
      expect(timeToMinutes('24:00')).assertEqual(-1);
      expect(timeToMinutes('19:60')).assertEqual(-1);
      expect(isValidTime('8:5')).assertTrue();
      expect(isValidTime('abc')).assertFalse();
      expect(minutesToTime(1140)).assertEqual('19:00');
      expect(minutesToTime(1440)).assertEqual('00:00');
      expect(minutesToTime(-30)).assertEqual('23:30');
    });

    it('formatsDays', 0, () => {
      expect(daysToText([1, 3, 7])).assertEqual('周一 三 日');
      expect(daysToText([])).assertEqual('未设置');
    });

    it('buildsSingleSegmentWithoutWindows', 0, () => {
      const lock: LockPlan = makeLock('19:00', '22:00', [1, 2, 3, 4, 5, 6, 7], ['study']);
      const segments: StrategySegment[] = buildSegments(lock, []);
      expect(segments.length).assertEqual(1);
      expect(segments[0].name).assertEqual('tm_lock_1');
      expect(segments[0].startTime).assertEqual('19:00');
      expect(segments[0].endTime).assertEqual('22:00');
      expect(segments[0].days.length).assertEqual(7);
      expect(segments[0].appTokens.length).assertEqual(1);
      expect(segments[0].appTokens[0]).assertEqual('study');
    });

    it('splitsLockPeriodByAllowWindow', 0, () => {
      const lock: LockPlan = makeLock('19:00', '22:00', [1, 2, 3, 4, 5, 6, 7], ['study']);
      const windows: AllowWindow[] = [makeWindow('w1', '20:00', '20:30', [1], ['game'])];
      const segments: StrategySegment[] = buildSegments(lock, windows);
      expect(segments.length).assertEqual(4);

      const before: StrategySegment | undefined = findSegment(segments, '19:00', '20:00');
      const during: StrategySegment | undefined = findSegment(segments, '20:00', '20:30');
      const after: StrategySegment | undefined = findSegment(segments, '20:30', '22:00');
      const otherDays: StrategySegment | undefined = findSegment(segments, '19:00', '22:00');
      expect(before !== undefined).assertTrue();
      expect(during !== undefined).assertTrue();
      expect(after !== undefined).assertTrue();
      expect(otherDays !== undefined).assertTrue();
      if (during !== undefined) {
        expect(during.appTokens.length).assertEqual(2);
        expect(during.appTokens.indexOf('game') >= 0).assertTrue();
        expect(during.days.length).assertEqual(1);
        expect(during.days[0]).assertEqual(1);
      }
      if (otherDays !== undefined) {
        expect(otherDays.days.length).assertEqual(6);
        expect(otherDays.days.indexOf(1)).assertEqual(-1);
        expect(otherDays.appTokens.length).assertEqual(1);
      }
    });

    it('ignoresDisabledWindowAndDisabledLock', 0, () => {
      const lock: LockPlan = makeLock('19:00', '22:00', [1], []);
      const disabledWindow: AllowWindow = makeWindow('w1', '20:00', '20:30', [1], ['game']);
      disabledWindow.enabled = false;
      expect(buildSegments(lock, [disabledWindow]).length).assertEqual(1);
      const disabledLock: LockPlan = makeLock('19:00', '22:00', [1], []);
      disabledLock.enabled = false;
      expect(buildSegments(disabledLock, []).length).assertEqual(0);
    });

    it('handlesCrossMidnightLockAndWindow', 0, () => {
      const lock: LockPlan = makeLock('23:00', '01:00', [1], ['study']);
      const windows: AllowWindow[] = [makeWindow('w1', '23:30', '00:15', [1], ['game'])];
      const segments: StrategySegment[] = buildSegments(lock, windows);
      expect(segments.length).assertEqual(3);
      const bonus: StrategySegment | undefined = findSegment(segments, '23:30', '00:15');
      expect(bonus !== undefined).assertTrue();
      if (bonus !== undefined) {
        expect(bonus.appTokens.length).assertEqual(2);
        expect(bonus.days[0]).assertEqual(1);
      }
    });

    it('mergesIdenticalSegmentsAcrossDays', 0, () => {
      const lock: LockPlan = makeLock('19:00', '22:00', [1, 2, 3, 4, 5, 6, 7], []);
      const windows: AllowWindow[] = [makeWindow('w1', '20:00', '20:30', [6, 7], ['game'])];
      const segments: StrategySegment[] = buildSegments(lock, windows);
      const weekendBonus: StrategySegment | undefined = findSegment(segments, '20:00', '20:30');
      expect(weekendBonus !== undefined).assertTrue();
      if (weekendBonus !== undefined) {
        expect(weekendBonus.days.length).assertEqual(2);
        expect(weekendBonus.days[0]).assertEqual(6);
        expect(weekendBonus.days[1]).assertEqual(7);
      }
    });

    it('checksLockActiveAt', 0, () => {
      const lock: LockPlan = makeLock('19:00', '22:00', [1], []);
      expect(isLockActiveAt(lock, new Date(2026, 11, 28, 19, 0))).assertTrue();
      expect(isLockActiveAt(lock, new Date(2026, 11, 28, 21, 59))).assertTrue();
      expect(isLockActiveAt(lock, new Date(2026, 11, 28, 22, 0))).assertFalse();
      expect(isLockActiveAt(lock, new Date(2026, 11, 28, 18, 59))).assertFalse();
      expect(isLockActiveAt(lock, new Date(2026, 11, 29, 20, 0))).assertFalse();

      const overnight: LockPlan = makeLock('23:00', '01:00', [1], []);
      expect(isLockActiveAt(overnight, new Date(2026, 11, 28, 23, 30))).assertTrue();
      expect(isLockActiveAt(overnight, new Date(2026, 11, 29, 0, 30))).assertTrue();
      expect(isLockActiveAt(overnight, new Date(2026, 11, 29, 23, 30))).assertFalse();
      expect(isLockActiveAt(overnight, new Date(2026, 11, 28, 0, 30))).assertFalse();
    });
  });

  describe('QuotaLogic', () => {
    it('computesRemainingExits', 0, () => {
      const quota: QuotaState = {
        month: '2026-12',
        exitLimit: 3,
        usedExits: 1,
        bonusExits: 1,
        lastBonusDate: ''
      };
      expect(remainingExits(quota)).assertEqual(3);
      const usedUp: QuotaState = {
        month: '2026-12',
        exitLimit: 2,
        usedExits: 5,
        bonusExits: 0,
        lastBonusDate: ''
      };
      expect(remainingExits(usedUp)).assertEqual(0);
    });

    it('clampsExitLimitAndConsumesExit', 0, () => {
      const quota: QuotaState = {
        month: '2026-12',
        exitLimit: 3,
        usedExits: 0,
        bonusExits: 0,
        lastBonusDate: ''
      };
      const raised: QuotaState = withExitLimit(quota, 100, '2026-12');
      expect(raised.exitLimit).assertEqual(10);
      const lowered: QuotaState = withExitLimit(quota, -100, '2026-12');
      expect(lowered.exitLimit).assertEqual(1);
      const consumed: QuotaState = withConsumedExit(quota, '2026-12');
      expect(consumed.usedExits).assertEqual(1);
      expect(quota.usedExits).assertEqual(0);
    });

    it('evaluatesHealthBonusConditions', 0, () => {
      const health: HealthSnapshot = {
        connected: true,
        todaySteps: 6500,
        stepGoal: 6000,
        lastSyncDate: '2026-12-31',
        lastSyncTime: 1000
      };
      const quota: QuotaState = {
        month: '2026-12',
        exitLimit: 3,
        usedExits: 0,
        bonusExits: 0,
        lastBonusDate: ''
      };
      expect(canClaimHealthBonus(health, quota, '2026-12-31')).assertTrue();
      expect(canClaimHealthBonus(health, quota, '2027-01-01')).assertFalse();

      const notEnough: HealthSnapshot = {
        connected: true,
        todaySteps: 100,
        stepGoal: 6000,
        lastSyncDate: '2026-12-31',
        lastSyncTime: 1000
      };
      expect(canClaimHealthBonus(notEnough, quota, '2026-12-31')).assertFalse();

      const granted: QuotaState = withGrantedBonus(quota, '2026-12', '2026-12-31');
      expect(granted.bonusExits).assertEqual(1);
      expect(granted.lastBonusDate).assertEqual('2026-12-31');
      expect(canClaimHealthBonus(health, granted, '2026-12-31')).assertFalse();

      const capped: QuotaState = {
        month: '2026-12',
        exitLimit: 3,
        usedExits: 0,
        bonusExits: 3,
        lastBonusDate: ''
      };
      expect(canClaimHealthBonus(health, capped, '2026-12-31')).assertFalse();
    });

    it('updatesHealthSnapshotsImmutably', 0, () => {
      const health: HealthSnapshot = {
        connected: false,
        todaySteps: 0,
        stepGoal: 6000,
        lastSyncDate: '',
        lastSyncTime: 0
      };
      const synced: HealthSnapshot = withSyncedSteps(health, 1234, '2026-12-31', 5000);
      expect(synced.connected).assertTrue();
      expect(synced.todaySteps).assertEqual(1234);
      expect(synced.lastSyncDate).assertEqual('2026-12-31');
      expect(health.todaySteps).assertEqual(0);

      const higher: HealthSnapshot = withStepGoal(synced, 500);
      expect(higher.stepGoal).assertEqual(6500);
      const min: HealthSnapshot = withStepGoal(synced, -99999);
      expect(min.stepGoal).assertEqual(1000);
      const max: HealthSnapshot = withStepGoal(synced, 99999);
      expect(max.stepGoal).assertEqual(30000);
    });
  });
}
