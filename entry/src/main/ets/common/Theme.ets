export const CARD_BG: string = '#FFFFFF';
export const PRIMARY: string = '#2F6FED';
export const PRIMARY_TEXT: string = '#0B1B3A';
export const SELECTED_BG: string = '#DCE8FF';
export const SOFT_BG: string = '#E3EEFF';
export const CHIP_BG: string = '#EEF3FB';
export const PAGE_BG: string = '#F2F6FC';
export const SUCCESS: string = '#2E9E5B';
export const DISABLED_BG: string = '#C9D6EA';
export const TEXT_MAIN: string = '#1F2A44';
export const TEXT_SUB: string = '#6B7A90';
export const WEEK_DAYS: number[] = [1, 2, 3, 4, 5, 6, 7];
export const DAY_NAMES: string[] = ['一', '二', '三', '四', '五', '六', '日'];

export function formatTime(hour: number, minute: number): string {
  const h: string = hour < 10 ? `0${hour}` : `${hour}`;
  const m: string = minute < 10 ? `0${minute}` : `${minute}`;
  return `${h}:${m}`;
}
