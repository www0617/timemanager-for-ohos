import { AllowWindow, LockPlan, StrategySegment } from '../model/TimeModels';

export function timeToMinutes(value: string): number {
  const parts: string[] = value.split(':');
  if (parts.length !== 2) {
    return -1;
  }
  const hour: number = Number(parts[0]);
  const minute: number = Number(parts[1]);
  if (isNaN(hour) || isNaN(minute)) {
    return -1;
  }
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    return -1;
  }
  return hour * 60 + minute;
}

export function isValidTime(value: string): boolean {
  return timeToMinutes(value) >= 0;
}

export function minutesToTime(total: number): string {
  let normalized: number = total % 1440;
  if (normalized < 0) {
    normalized += 1440;
  }
  const hour: number = Math.floor(normalized / 60);
  const minute: number = normalized % 60;
  const hourText: string = hour < 10 ? `0${hour}` : `${hour}`;
  const minuteText: string = minute < 10 ? `0${minute}` : `${minute}`;
  return `${hourText}:${minuteText}`;
}

export function daysToText(days: number[]): string {
  if (days.length === 0) {
    return '未设置';
  }
  const names: string = '一二三四五六日';
  let result: string = '';
  for (let i = 0; i < days.length; i++) {
    const day: number = days[i];
    if (day >= 1 && day <= 7) {
      if (result.length > 0) {
        result += ' ';
      }
      result += names.charAt(day - 1);
    }
  }
  return `周${result}`;
}

function uniqueSortedTokens(tokens: string[]): string[] {
  const result: string[] = [];
  for (let i = 0; i < tokens.length; i++) {
    if (tokens[i].length > 0 && result.indexOf(tokens[i]) < 0) {
      result.push(tokens[i]);
    }
  }
  result.sort();
  return result;
}

function uniqueSortedDays(days: number[]): number[] {
  const result: number[] = [];
  for (let i = 0; i < days.length; i++) {
    if (days[i] >= 1 && days[i] <= 7 && result.indexOf(days[i]) < 0) {
      result.push(days[i]);
    }
  }
  result.sort();
  return result;
}

class SegmentGroup {
  key: string;
  startTime: string;
  endTime: string;
  appTokens: string[];
  days: number[];

  constructor(key: string, startTime: string, endTime: string, appTokens: string[], days: number[]) {
    this.key = key;
    this.startTime = startTime;
    this.endTime = endTime;
    this.appTokens = appTokens;
    this.days = days;
  }
}

class ActiveWindow {
  startAbs: number;
  endAbs: number;
  tokens: string[];

  constructor(startAbs: number, endAbs: number, tokens: string[]) {
    this.startAbs = startAbs;
    this.endAbs = endAbs;
    this.tokens = tokens;
  }
}

function pushUniqueNumber(target: number[], value: number): void {
  if (target.indexOf(value) < 0) {
    target.push(value);
  }
}

function pushUniqueString(target: string[], value: string): void {
  if (target.indexOf(value) < 0) {
    target.push(value);
  }
}

function collectDaySegments(lock: LockPlan, windows: AllowWindow[], day: number, groups: Map<string, SegmentGroup>): void {
  const lockStartMin: number = timeToMinutes(lock.startTime);
  const lockEndMin: number = timeToMinutes(lock.endTime);
  if (lockStartMin < 0 || lockEndMin < 0) {
    return;
  }
  const lockDuration: number = (lockEndMin - lockStartMin + 1440) % 1440;
  if (lockDuration <= 0) {
    return;
  }
  const lockA: number = day * 1440 + lockStartMin;
  const lockB: number = lockA + lockDuration;

  const active: ActiveWindow[] = [];
  for (let i = 0; i < windows.length; i++) {
    const win: AllowWindow = windows[i];
    if (!win.enabled) {
      continue;
    }
    const wStartMin: number = timeToMinutes(win.startTime);
    const wEndMin: number = timeToMinutes(win.endTime);
    if (wStartMin < 0 || wEndMin < 0) {
      continue;
    }
    const wDuration: number = (wEndMin - wStartMin + 1440) % 1440;
    if (wDuration <= 0) {
      continue;
    }
    for (let j = 0; j < win.days.length; j++) {
      const wd: number = win.days[j];
      if (wd < 1 || wd > 7) {
        continue;
      }
      const wStartAbs: number = wd * 1440 + wStartMin;
      const wEndAbs: number = wStartAbs + wDuration;
      if (wEndAbs <= lockA || wStartAbs >= lockB) {
        continue;
      }
      active.push(new ActiveWindow(wStartAbs, wEndAbs, win.appTokens));
    }
  }

  const cuts: number[] = [lockA, lockB];
  for (let i = 0; i < active.length; i++) {
    pushUniqueNumber(cuts, Math.max(lockA, Math.min(lockB, active[i].startAbs)));
    pushUniqueNumber(cuts, Math.max(lockA, Math.min(lockB, active[i].endAbs)));
  }
  cuts.sort((a: number, b: number): number => a - b);

  for (let i = 0; i < cuts.length - 1; i++) {
    const a: number = cuts[i];
    const b: number = cuts[i + 1];
    if (b <= a) {
      continue;
    }
    const mid: number = a + (b - a) / 2;
    const tokens: string[] = [];
    for (let t = 0; t < lock.whitelistTokens.length; t++) {
      pushUniqueString(tokens, lock.whitelistTokens[t]);
    }
    for (let w = 0; w < active.length; w++) {
      if (active[w].startAbs <= mid && active[w].endAbs > mid) {
        for (let t = 0; t < active[w].tokens.length; t++) {
          pushUniqueString(tokens, active[w].tokens[t]);
        }
      }
    }
    const sortedTokens: string[] = uniqueSortedTokens(tokens);
    const startText: string = minutesToTime(a);
    const endText: string = minutesToTime(b);
    const key: string = `${startText}-${endText}-${sortedTokens.join(',')}`;
    const startDay: number = ((Math.floor(a / 1440) - 1) % 7 + 7) % 7 + 1;
    const existing: SegmentGroup | undefined = groups.get(key);
    if (existing !== undefined) {
      pushUniqueNumber(existing.days, startDay);
    } else {
      groups.set(key, new SegmentGroup(key, startText, endText, sortedTokens, [startDay]));
    }
  }
}

export function buildSegments(lock: LockPlan, windows: AllowWindow[]): StrategySegment[] {
  const groups: Map<string, SegmentGroup> = new Map<string, SegmentGroup>();
  if (!lock.enabled) {
    return [];
  }
  const lockDays: number[] = uniqueSortedDays(lock.days);
  if (lockDays.length === 0) {
    return [];
  }
  for (let i = 0; i < lockDays.length; i++) {
    collectDaySegments(lock, windows, lockDays[i], groups);
  }
  const segments: StrategySegment[] = [];
  const keys: string[] = [];
  groups.forEach((value: SegmentGroup) => {
    keys.push(value.key);
  });
  keys.sort();
  for (let i = 0; i < keys.length; i++) {
    const group: SegmentGroup | undefined = groups.get(keys[i]);
    if (group === undefined) {
      continue;
    }
    segments.push({
      name: `tm_lock_${segments.length + 1}`,
      startTime: group.startTime,
      endTime: group.endTime,
      days: uniqueSortedDays(group.days),
      appTokens: group.appTokens
    });
  }
  return segments;
}

function dayOfWeek(now: Date): number {
  const raw: number = now.getDay();
  return raw === 0 ? 7 : raw;
}

export function isLockActiveAt(lock: LockPlan, now: Date): boolean {
  if (!lock.enabled) {
    return false;
  }
  const startMin: number = timeToMinutes(lock.startTime);
  const endMin: number = timeToMinutes(lock.endTime);
  if (startMin < 0 || endMin < 0 || startMin === endMin) {
    return false;
  }
  const cur: number = now.getHours() * 60 + now.getMinutes();
  const today: number = dayOfWeek(now);
  if (startMin < endMin) {
    return lock.days.indexOf(today) >= 0 && cur >= startMin && cur < endMin;
  }
  if (lock.days.indexOf(today) >= 0 && cur >= startMin) {
    return true;
  }
  const yesterday: number = today === 1 ? 7 : today - 1;
  return lock.days.indexOf(yesterday) >= 0 && cur < endMin;
}

export function nextWindowId(): string {
  return `win_${Date.now()}_${Math.floor(Math.random() * 100000)}`;
}
