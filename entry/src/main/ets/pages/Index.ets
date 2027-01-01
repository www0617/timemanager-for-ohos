import { common } from '@kit.AbilityKit';
import { guardService } from '@kit.ScreenTimeGuardKit';
import {
  AllowWindow,
  HealthSnapshot,
  LockPlan,
  MAX_BONUS_PER_MONTH,
  QuotaState
} from '../model/TimeModels';
import {
  CARD_BG,
  CHIP_BG,
  DISABLED_BG,
  PAGE_BG,
  PRIMARY,
  PRIMARY_TEXT,
  SELECTED_BG,
  SOFT_BG,
  SUCCESS,
  TEXT_MAIN,
  TEXT_SUB,
  formatTime
} from '../common/Theme';
import { DayChips } from '../components/DayChips';
import { daysToText, isValidTime, nextWindowId } from '../service/LockStrategyBuilder';
import { GuardHelper } from '../service/GuardHelper';
import { HealthHelper } from '../service/HealthHelper';
import {
  canClaimHealthBonus,
  remainingExits,
  withConsumedExit,
  withExitLimit,
  withGrantedBonus,
  withResetStaleSteps,
  withStepGoal,
  withSyncedSteps
} from '../service/QuotaLogic';
import { currentDateKey, currentMonthKey, TimeStore } from '../service/TimeStore';

const TAB_LABELS: string[] = ['锁机', '白名单时段', '健康设备'];

@Entry
@Component
struct Index {
  @State activeTab: number = 0;
  @State guardSupported: boolean = true;
  @State guardAuthed: boolean = false;
  @State statusMessage: string = '';
  @State lockPlan: LockPlan = {
    enabled: true,
    startTime: '19:00',
    endTime: '22:00',
    days: [1, 2, 3, 4, 5, 6, 7],
    whitelistTokens: []
  };
  @State windows: AllowWindow[] = [];
  @State quota: QuotaState = {
    month: '',
    exitLimit: 3,
    usedExits: 0,
    bonusExits: 0,
    lastBonusDate: ''
  };
  @State health: HealthSnapshot = {
    connected: false,
    todaySteps: 0,
    stepGoal: 6000,
    lastSyncDate: '',
    lastSyncTime: 0
  };
  @State lockRunning: boolean = false;
  @State busy: boolean = false;
  @State previewText: string = '';
  @State draftTitle: string = '';
  @State draftStart: string = '20:00';
  @State draftEnd: string = '20:30';
  @State draftDays: number[] = [1, 2, 3, 4, 5];
  @State draftTokens: string[] = [];

  aboutToAppear(): void {
    this.initPage();
  }

  private async initPage(): Promise<void> {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await TimeStore.init(context);
    this.lockPlan = TimeStore.loadLockPlan();
    this.windows = TimeStore.loadWindows();
    this.quota = TimeStore.loadQuota();
    this.health = TimeStore.loadHealth();
    this.lockRunning = TimeStore.loadLockRunning();
    this.guardSupported = GuardHelper.isSupported();
    if (this.guardSupported) {
      const status: guardService.AuthStatus = await GuardHelper.getAuthStatus();
      this.guardAuthed = status === guardService.AuthStatus.AUTH_GRANTED;
    }
    this.updatePreview();
  }

  private updatePreview(): void {
    const count: number = GuardHelper.countSegments(this.lockPlan, this.windows);
    if (count === 0) {
      this.previewText = '当前锁机时段无效，无法生成守护策略';
      return;
    }
    this.previewText = `将生成 ${count} 条守护策略（基础白名单 ${this.lockPlan.whitelistTokens.length} 个应用，叠加 ${this.windows.length} 个白名单时段）`;
  }

  private guardStatusText(): string {
    if (!this.guardSupported) {
      return '设备不支持';
    }
    return this.guardAuthed ? '已授权' : '未授权';
  }

  private healthStatusText(): string {
    return this.health.connected ? '已连接' : '未连接';
  }

  private lastSyncText(): string {
    if (this.health.lastSyncDate.length === 0) {
      return '尚未同步数据';
    }
    return `上次同步：${this.health.lastSyncDate}`;
  }

  private canClaimBonus(): boolean {
    return canClaimHealthBonus(this.health, this.quota, currentDateKey());
  }

  private openTimePicker(current: string, onPicked: (value: string) => void): void {
    let hour: number = 0;
    let minute: number = 0;
    if (isValidTime(current)) {
      const parts: string[] = current.split(':');
      hour = Number(parts[0]);
      minute = Number(parts[1]);
    }
    const selected: Date = new Date();
    selected.setHours(hour, minute, 0, 0);
    TimePickerDialog.show({
      selected: selected,
      useMilitaryTime: true,
      onAccept: (value: TimePickerResult): void => {
        onPicked(formatTime(value.hour, value.minute));
      }
    });
  }

  private async requestGuardAuth(): Promise<void> {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.busy = true;
    const message: string = await GuardHelper.requestAuth(context);
    this.busy = false;
    this.statusMessage = message;
    if (this.guardSupported) {
      const status: guardService.AuthStatus = await GuardHelper.getAuthStatus();
      this.guardAuthed = status === guardService.AuthStatus.AUTH_GRANTED;
    }
  }

  private async persistLock(): Promise<void> {
    await TimeStore.saveLockPlan(this.lockPlan);
    this.updatePreview();
    await this.reapplyIfRunning();
  }

  private async reapplyIfRunning(): Promise<void> {
    if (!this.lockRunning) {
      return;
    }
    const message: string = await GuardHelper.applyPlan(this.lockPlan, this.windows);
    if (this.guardSupported) {
      this.statusMessage = message;
    }
  }

  private ensureEditable(): boolean {
    if (this.lockRunning) {
      this.statusMessage = '锁机进行中，禁止修改白名单与锁机设置，请先提前退出锁机';
      return false;
    }
    return true;
  }

  private async toggleLockEnabled(isOn: boolean): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    this.lockPlan.enabled = isOn;
    await this.persistLock();
  }

  private async setLockStart(value: string): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    this.lockPlan.startTime = value;
    await this.persistLock();
  }

  private async setLockEnd(value: string): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    this.lockPlan.endTime = value;
    await this.persistLock();
  }

  private toggleDayInList(days: number[], day: number): number[] {
    const next: number[] = days.slice();
    const index: number = next.indexOf(day);
    if (index >= 0) {
      next.splice(index, 1);
    } else {
      next.push(day);
    }
    next.sort((a: number, b: number): number => a - b);
    return next;
  }

  private async toggleLockDay(day: number): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    this.lockPlan.days = this.toggleDayInList(this.lockPlan.days, day);
    await this.persistLock();
  }

  private async pickWhitelistApps(): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.lockPlan.whitelistTokens = await GuardHelper.pickApps(context, this.lockPlan.whitelistTokens);
    await this.persistLock();
  }

  private async clearWhitelistApps(): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    this.lockPlan.whitelistTokens = [];
    await this.persistLock();
  }

  private async changeExitLimit(delta: number): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    const next: QuotaState = withExitLimit(this.quota, delta, currentMonthKey());
    this.quota = next;
    await TimeStore.saveQuota(next);
  }

  private async startLock(): Promise<void> {
    if (!this.lockPlan.enabled) {
      this.statusMessage = '请先打开锁机时段开关';
      return;
    }
    if (this.lockPlan.days.length === 0) {
      this.statusMessage = '请至少选择一个重复日期';
      return;
    }
    if (this.lockPlan.startTime === this.lockPlan.endTime) {
      this.statusMessage = '锁机开始时间与结束时间不能相同';
      return;
    }
    this.busy = true;
    const message: string = this.guardSupported ?
      await GuardHelper.applyPlan(this.lockPlan, this.windows) :
      '当前设备不支持屏幕时间守护，已在本应用内记录锁机状态';
    this.busy = false;
    if (!this.guardSupported) {
      this.lockRunning = true;
      this.statusMessage = message;
    } else if (message.indexOf('锁机已生效') === 0) {
      this.lockRunning = true;
      this.guardAuthed = true;
      this.statusMessage = message;
    } else {
      this.statusMessage = message;
      return;
    }
    this.health = withResetStaleSteps(this.health, currentDateKey());
    await TimeStore.saveLockRunning(true);
  }

  private confirmExitLock(): void {
    const remaining: number = remainingExits(this.quota);
    if (remaining <= 0) {
      this.statusMessage = `本月提前退出额度已用完（上限 ${this.quota.exitLimit} 次 + 健康奖励 ${this.quota.bonusExits} 次），下月 1 日自动重置，请继续专注`;
      return;
    }
    AlertDialog.show({
      title: '提前退出锁机',
      message: `本次退出将消耗 1 次本月额度，剩余 ${remaining} 次。确定要退出吗？`,
      primaryButton: {
        value: '继续专注',
        action: () => {
        }
      },
      secondaryButton: {
        value: '确认退出',
        action: () => {
          this.exitLock();
        }
      }
    });
  }

  private async exitLock(): Promise<void> {
    this.busy = true;
    await GuardHelper.stopManagedStrategies();
    this.busy = false;
    this.lockRunning = false;
    const next: QuotaState = withConsumedExit(this.quota, currentMonthKey());
    this.quota = next;
    await TimeStore.saveQuota(next);
    await TimeStore.saveLockRunning(false);
    this.statusMessage = `已退出锁机，本月剩余退出额度 ${remainingExits(next)} 次`;
  }

  private async pickDraftApps(): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.draftTokens = await GuardHelper.pickApps(context, this.draftTokens);
  }

  private toggleDraftDay(day: number): void {
    if (!this.ensureEditable()) {
      return;
    }
    this.draftDays = this.toggleDayInList(this.draftDays, day);
  }

  private validateDraft(): string {
    if (this.draftTitle.trim().length === 0) {
      return '请填写白名单时段名称';
    }
    if (!isValidTime(this.draftStart) || !isValidTime(this.draftEnd)) {
      return '请设置正确的时间';
    }
    if (this.draftStart === this.draftEnd) {
      return '时段开始与结束时间不能相同';
    }
    if (this.draftDays.length === 0) {
      return '请至少选择一个重复日期';
    }
    if (this.draftTokens.length === 0) {
      return '请选择该时段允许使用的应用';
    }
    return '';
  }

  private async addWindow(): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    const error: string = this.validateDraft();
    if (error.length > 0) {
      this.statusMessage = error;
      return;
    }
    const item: AllowWindow = {
      id: nextWindowId(),
      title: this.draftTitle.trim(),
      appTokens: this.draftTokens,
      startTime: this.draftStart,
      endTime: this.draftEnd,
      days: this.draftDays,
      enabled: true
    };
    const next: AllowWindow[] = this.windows.slice();
    next.push(item);
    this.windows = next;
    this.draftTitle = '';
    this.draftTokens = [];
    await TimeStore.saveWindows(this.windows);
    this.updatePreview();
    await this.reapplyIfRunning();
    this.statusMessage = `已保存白名单时段“${item.title}”`;
  }

  private async setWindowEnabled(index: number, isOn: boolean): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    const next: AllowWindow[] = [];
    for (let i = 0; i < this.windows.length; i++) {
      const win: AllowWindow = this.windows[i];
      if (i === index) {
        next.push({
          id: win.id,
          title: win.title,
          appTokens: win.appTokens,
          startTime: win.startTime,
          endTime: win.endTime,
          days: win.days,
          enabled: isOn
        });
      } else {
        next.push(win);
      }
    }
    this.windows = next;
    await TimeStore.saveWindows(next);
    this.updatePreview();
    await this.reapplyIfRunning();
  }

  private async removeWindow(index: number): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    const next: AllowWindow[] = [];
    for (let i = 0; i < this.windows.length; i++) {
      if (i !== index) {
        next.push(this.windows[i]);
      }
    }
    this.windows = next;
    await TimeStore.saveWindows(next);
    this.updatePreview();
    await this.reapplyIfRunning();
  }

  private async connectHealth(): Promise<void> {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.busy = true;
    await HealthHelper.init(context);
    const message: string = await HealthHelper.requestAuth(context);
    this.busy = false;
    this.statusMessage = message;
    if (message.indexOf('已连接运动健康') === 0) {
      this.health.connected = true;
      await TimeStore.saveHealth(this.health);
      await this.refreshSteps();
    }
  }

  private async refreshSteps(): Promise<void> {
    this.busy = true;
    const steps: number = await HealthHelper.readTodaySteps();
    this.busy = false;
    if (steps < 0) {
      this.statusMessage = '读取步数失败，请确认已授权运动健康数据并已开启健康服务';
      return;
    }
    this.health = withSyncedSteps(this.health, steps, currentDateKey(), Date.now());
    await TimeStore.saveHealth(this.health);
    this.statusMessage = `步数已同步：今日 ${steps} 步`;
  }

  private async changeStepGoal(delta: number): Promise<void> {
    if (!this.ensureEditable()) {
      return;
    }
    this.health = withStepGoal(this.health, delta);
    await TimeStore.saveHealth(this.health);
  }

  private async claimBonus(): Promise<void> {
    if (!this.canClaimBonus()) {
      this.statusMessage = '今日尚未达成步数目标，或今日已兑换过健康奖励';
      return;
    }
    const next: QuotaState = withGrantedBonus(this.quota, currentMonthKey(), currentDateKey());
    this.quota = next;
    await TimeStore.saveQuota(next);
    this.statusMessage = `已用今日步数兑换 1 次退出额度，本月剩余 ${remainingExits(next)} 次`;
  }

  @Builder
  buildHeader() {
    Column({ space: 4 }) {
      Text('锁机时间管理')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT_MAIN)
      Text('锁机期间按白名单时段自动放行指定应用，健康步数兑换退出额度')
        .fontSize(12)
        .fontColor(TEXT_SUB)
      if (this.statusMessage.length > 0) {
        Text(this.statusMessage)
          .fontSize(13)
          .fontColor(PRIMARY)
          .padding(10)
          .width('100%')
          .backgroundColor(SOFT_BG)
          .borderRadius(10)
          .margin({ top: 6 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 16, bottom: 4 })
  }

  @Builder
  buildTabBar() {
    Row({ space: 8 }) {
      ForEach(TAB_LABELS, (label: string, index: number) => {
        Text(label)
          .fontSize(15)
          .fontWeight(this.activeTab === index ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(this.activeTab === index ? PRIMARY : TEXT_SUB)
          .backgroundColor(this.activeTab === index ? SELECTED_BG : CARD_BG)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .borderRadius(20)
          .onClick(() => {
            this.activeTab = index;
          })
      }, (label: string, index: number): string => `${index}_${label}`)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }

  @Builder
  buildGuardCard() {
    Column({ space: 8 }) {
      Row() {
        Text('屏幕时间守护')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
        Blank()
        Text(this.guardStatusText())
          .fontSize(13)
          .fontColor(this.guardAuthed ? SUCCESS : PRIMARY)
      }
      .width('100%')

      Text('通过系统“健康使用设备”拦截锁机时段内不在白名单的应用。授权时同时开启防卸载保护：锁机策略生效期间无法在设置中卸载本应用，停止/退出锁机后才可卸载。')
        .fontSize(12)
        .fontColor(TEXT_SUB)
      Button(this.guardAuthed ? '重新授权' : '授权屏幕时间守护')
        .width('100%')
        .height(40)
        .backgroundColor(PRIMARY)
        .fontColor(PRIMARY_TEXT)
        .onClick(() => {
          this.requestGuardAuth();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD_BG)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildLockScheduleCard() {
    Column({ space: 10 }) {
      Row() {
        Text('锁机时段')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.lockPlan.enabled })
          .selectedColor(PRIMARY)
          .enabled(!this.lockRunning)
          .opacity(this.lockRunning ? 0.45 : 1)
          .onChange((isOn: boolean) => {
            this.toggleLockEnabled(isOn);
          })
      }
      .width('100%')

      Row({ space: 10 }) {
        Text(this.lockPlan.startTime)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
          .opacity(this.lockRunning ? 0.45 : 1)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor(CHIP_BG)
          .borderRadius(10)
          .onClick(() => {
            this.openTimePicker(this.lockPlan.startTime, (value: string) => {
              this.setLockStart(value);
            });
          })
        Text('至')
          .fontSize(14)
          .fontColor(TEXT_SUB)
        Text(this.lockPlan.endTime)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
          .opacity(this.lockRunning ? 0.45 : 1)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor(CHIP_BG)
          .borderRadius(10)
          .onClick(() => {
            this.openTimePicker(this.lockPlan.endTime, (value: string) => {
              this.setLockEnd(value);
            });
          })
      }
      .width('100%')

      DayChips({
        selectedDays: this.lockPlan.days,
        disabled: this.lockRunning,
        onToggle: (day: number): void => {
          this.toggleLockDay(day);
        }
      })

      Text('重复日期：' + daysToText(this.lockPlan.days))
        .fontSize(12)
        .fontColor(TEXT_SUB)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD_BG)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildWhitelistCard() {
    Column({ space: 10 }) {
      Text('锁机基础白名单')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT_MAIN)
      Text(`锁机期间始终允许使用的应用：${this.lockPlan.whitelistTokens.length} 个`)
        .fontSize(13)
        .fontColor(TEXT_SUB)

      if (this.lockPlan.whitelistTokens.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.lockPlan.whitelistTokens, (token: string, index: number) => {
            Text(`应用 ${index + 1}`)
              .fontSize(12)
              .fontColor(TEXT_MAIN)
              .backgroundColor(CHIP_BG)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(12)
              .margin({ right: 6, bottom: 6 })
          }, (token: string): string => `wl_${token}`)
        }
        .width('100%')
      }

      Row({ space: 10 }) {
        Button('选择应用')
          .layoutWeight(1)
          .height(38)
          .backgroundColor(SOFT_BG)
          .fontColor(PRIMARY)
          .enabled(!this.lockRunning)
          .opacity(this.lockRunning ? 0.45 : 1)
          .onClick(() => {
            this.pickWhitelistApps();
          })
        if (this.lockPlan.whitelistTokens.length > 0) {
          Button('清空')
            .height(38)
            .backgroundColor(CHIP_BG)
            .fontColor(TEXT_SUB)
            .enabled(!this.lockRunning)
            .opacity(this.lockRunning ? 0.45 : 1)
            .onClick(() => {
              this.clearWhitelistApps();
            })
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD_BG)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildQuotaCard() {
    Column({ space: 10 }) {
      Row() {
        Text('每月退出上限')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
        Blank()
        Button('-')
          .width(36)
          .height(32)
          .backgroundColor(CHIP_BG)
          .fontColor(TEXT_MAIN)
          .enabled(!this.lockRunning)
          .opacity(this.lockRunning ? 0.45 : 1)
          .onClick(() => {
            this.changeExitLimit(-1);
          })
        Text(`${this.quota.exitLimit}`)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
          .width(40)
          .textAlign(TextAlign.Center)
        Button('+')
          .width(36)
          .height(32)
          .backgroundColor(CHIP_BG)
          .fontColor(TEXT_MAIN)
          .enabled(!this.lockRunning)
          .opacity(this.lockRunning ? 0.45 : 1)
          .onClick(() => {
            this.changeExitLimit(1);
          })
      }
      .width('100%')

      Text(`本月剩余 ${remainingExits(this.quota)} 次 · 已用 ${this.quota.usedExits} 次 · 健康奖励 ${this.quota.bonusExits}/${MAX_BONUS_PER_MONTH} 次`)
        .fontSize(13)
        .fontColor(TEXT_MAIN)
      Text(`额度按自然月统计，${this.quota.month} 结束后下月 1 日自动重置使用次数，上限设置保留。`)
        .fontSize(12)
        .fontColor(TEXT_SUB)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD_BG)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildControlCard() {
    Column({ space: 10 }) {
      Text('锁机控制')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT_MAIN)
      Text(this.previewText)
        .fontSize(12)
        .fontColor(TEXT_SUB)

      if (this.busy) {
        Text('处理中，请稍候…')
          .fontSize(14)
          .fontColor(PRIMARY)
      } else if (this.lockRunning) {
        Text('锁机进行中')
          .fontSize(14)
          .fontColor(SUCCESS)
        Button(`提前退出锁机（本月剩余 ${remainingExits(this.quota)} 次）`)
          .width('100%')
          .height(42)
          .backgroundColor(SOFT_BG)
          .fontColor(PRIMARY)
          .onClick(() => {
            this.confirmExitLock();
          })
      } else {
        Button('开启锁机')
          .width('100%')
          .height(42)
          .backgroundColor(PRIMARY)
          .fontColor(PRIMARY_TEXT)
          .onClick(() => {
            this.startLock();
          })
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD_BG)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildLockTab() {
    Column({ space: 12 }) {
      if (this.lockRunning) {
        Text('锁机进行中：白名单、锁机时段与退出上限已锁定，禁止修改以防绕过；如需修改请先「提前退出锁机」（消耗 1 次额度）。')
          .fontSize(13)
          .fontColor(PRIMARY)
          .padding(12)
          .width('100%')
          .backgroundColor(SOFT_BG)
          .borderRadius(12)
      }
      this.buildGuardCard()
      this.buildLockScheduleCard()
      this.buildWhitelistCard()
      this.buildQuotaCard()
      this.buildControlCard()
    }
    .width('100%')
  }

  @Builder
  buildWindowItem(win: AllowWindow, index: number) {
    Column({ space: 8 }) {
      Row() {
        Text(win.title)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: win.enabled })
          .selectedColor(PRIMARY)
          .enabled(!this.lockRunning)
          .opacity(this.lockRunning ? 0.45 : 1)
          .onChange((isOn: boolean) => {
            this.setWindowEnabled(index, isOn);
          })
      }
      .width('100%')

      Text(`${win.startTime} - ${win.endTime} · ${daysToText(win.days)} · 放行 ${win.appTokens.length} 个应用`)
        .fontSize(13)
        .fontColor(TEXT_SUB)

      Row() {
        Button('删除')
          .height(32)
          .backgroundColor(SOFT_BG)
          .fontColor(PRIMARY)
          .enabled(!this.lockRunning)
          .opacity(this.lockRunning ? 0.45 : 1)
          .onClick(() => {
            this.removeWindow(index);
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD_BG)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildWindowDraftCard() {
    Column({ space: 10 }) {
      Text('新增白名单时段')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT_MAIN)
        .opacity(this.lockRunning ? 0.45 : 1)

      TextInput({ placeholder: '时段名称，如“晚饭放松半小时”', text: this.draftTitle })
        .height(42)
        .backgroundColor(CHIP_BG)
        .borderRadius(10)
        .fontColor(TEXT_MAIN)
        .placeholderColor(TEXT_SUB)
        .caretColor(PRIMARY)
        .enabled(!this.lockRunning)
        .opacity(this.lockRunning ? 0.45 : 1)
        .onChange((value: string) => {
          if (!this.lockRunning) {
            this.draftTitle = value;
          }
        })

      Row({ space: 10 }) {
        Text(this.draftStart)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor(CHIP_BG)
          .borderRadius(10)
          .onClick(() => {
            this.openTimePicker(this.draftStart, (value: string) => {
              this.draftStart = value;
            });
          })
        Text('至')
          .fontSize(14)
          .fontColor(TEXT_SUB)
        Text(this.draftEnd)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor(CHIP_BG)
          .borderRadius(10)
          .onClick(() => {
            this.openTimePicker(this.draftEnd, (value: string) => {
              this.draftEnd = value;
            });
          })
      }
      .width('100%')

      DayChips({
        selectedDays: this.draftDays,
        disabled: this.lockRunning,
        onToggle: (day: number): void => {
          this.toggleDraftDay(day);
        }
      })

      Text(`该时段允许使用的应用：已选 ${this.draftTokens.length} 个`)
        .fontSize(13)
        .fontColor(TEXT_SUB)

      Row({ space: 10 }) {
        Button('选择应用')
          .layoutWeight(1)
          .height(38)
          .backgroundColor(SOFT_BG)
          .fontColor(PRIMARY)
          .enabled(!this.lockRunning)
          .opacity(this.lockRunning ? 0.45 : 1)
          .onClick(() => {
            this.pickDraftApps();
          })
        Button('保存时段')
          .layoutWeight(1)
          .height(38)
          .backgroundColor(PRIMARY)
          .fontColor(PRIMARY_TEXT)
          .enabled(!this.lockRunning)
          .opacity(this.lockRunning ? 0.45 : 1)
          .onClick(() => {
            this.addWindow();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD_BG)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildWindowTab() {
    Column({ space: 12 }) {
      if (this.lockRunning) {
        Text('锁机进行中：白名单时段已锁定，禁止新增/删除/启停，请先「提前退出锁机」（消耗 1 次额度）后再修改。')
          .fontSize(13)
          .fontColor(PRIMARY)
          .padding(12)
          .width('100%')
          .backgroundColor(SOFT_BG)
          .borderRadius(12)
      }
      Column({ space: 6 }) {
        Text('白名单时段')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
        Text('锁机期间某个时间段需要临时使用某个带娱乐性质的应用？把它加进“白名单时段”：到点系统自动放行，时段结束自动恢复拦截，无需提前退出锁机。')
          .fontSize(12)
          .fontColor(TEXT_SUB)
      }
      .width('100%')
      .padding(14)
      .backgroundColor(CARD_BG)
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)

      if (this.windows.length === 0) {
        Text('还没有白名单时段，在下方新增一个吧。')
          .fontSize(13)
          .fontColor(TEXT_SUB)
          .padding(14)
          .width('100%')
          .backgroundColor(CARD_BG)
          .borderRadius(16)
      }

      ForEach(this.windows, (win: AllowWindow, index: number) => {
        this.buildWindowItem(win, index)
      }, (win: AllowWindow): string => `${win.id}_${win.enabled}`)

      this.buildWindowDraftCard()
    }
    .width('100%')
  }

  @Builder
  buildHealthConnectCard() {
    Column({ space: 8 }) {
      Row() {
        Text('健康管理设备')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
        Blank()
        Text(this.healthStatusText())
          .fontSize(13)
          .fontColor(this.health.connected ? SUCCESS : PRIMARY)
      }
      .width('100%')

      Text('通过运动健康服务连接手机 / 手表 / 手环数据，读取今日步数作为健康自律依据。达成每日步数目标可兑换 1 次锁机退出额度，每月最多兑换 3 次。')
        .fontSize(12)
        .fontColor(TEXT_SUB)

      Button(this.health.connected ? '重新连接健康设备' : '连接健康设备')
        .width('100%')
        .height(40)
        .backgroundColor(PRIMARY)
        .fontColor(PRIMARY_TEXT)
        .onClick(() => {
          this.connectHealth();
        })

      Button('刷新今日步数')
        .width('100%')
        .height(38)
        .backgroundColor(SOFT_BG)
        .fontColor(PRIMARY)
        .onClick(() => {
          this.refreshSteps();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD_BG)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildHealthDataCard() {
    Column({ space: 10 }) {
      Text('今日健康数据')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT_MAIN)
      Text(`今日步数：${this.health.todaySteps} / ${this.health.stepGoal} 步`)
        .fontSize(15)
        .fontColor(TEXT_MAIN)
      Text(this.lastSyncText())
        .fontSize(12)
        .fontColor(TEXT_SUB)

      Row() {
        Text('每日步数目标')
          .fontSize(14)
          .fontColor(TEXT_MAIN)
        Blank()
        Button('-')
          .width(36)
          .height(32)
          .backgroundColor(CHIP_BG)
          .fontColor(TEXT_MAIN)
          .enabled(!this.lockRunning)
          .opacity(this.lockRunning ? 0.45 : 1)
          .onClick(() => {
            this.changeStepGoal(-500);
          })
        Text(`${this.health.stepGoal}`)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_MAIN)
          .width(64)
          .textAlign(TextAlign.Center)
        Button('+')
          .width(36)
          .height(32)
          .backgroundColor(CHIP_BG)
          .fontColor(TEXT_MAIN)
          .enabled(!this.lockRunning)
          .opacity(this.lockRunning ? 0.45 : 1)
          .onClick(() => {
            this.changeStepGoal(500);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD_BG)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildHealthBonusCard() {
    Column({ space: 10 }) {
      Text('健康奖励额度')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT_MAIN)
      Text(`本月已兑换 ${this.quota.bonusExits}/${MAX_BONUS_PER_MONTH} 次，当前锁机剩余退出额度 ${remainingExits(this.quota)} 次`)
        .fontSize(13)
        .fontColor(TEXT_MAIN)
      Text('今日达到步数目标后同步数据，即可兑换 1 次退出额度，每天限 1 次，每月最多 3 次。')
        .fontSize(12)
        .fontColor(TEXT_SUB)
      Button('用今日步数兑换 1 次退出额度')
        .width('100%')
        .height(40)
        .backgroundColor(this.canClaimBonus() ? PRIMARY : DISABLED_BG)
        .fontColor(PRIMARY_TEXT)
        .enabled(this.canClaimBonus())
        .onClick(() => {
          this.claimBonus();
        })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD_BG)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildHealthTab() {
    Column({ space: 12 }) {
      this.buildHealthConnectCard()
      this.buildHealthDataCard()
      this.buildHealthBonusCard()
    }
    .width('100%')
  }

  build() {
    Column() {
      this.buildHeader()
      this.buildTabBar()
      Scroll() {
        Column() {
          if (this.activeTab === 0) {
            this.buildLockTab()
          } else if (this.activeTab === 1) {
            this.buildWindowTab()
          } else {
            this.buildHealthTab()
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }
}
