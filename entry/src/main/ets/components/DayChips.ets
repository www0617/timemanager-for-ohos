import {
  CHIP_BG,
  DAY_NAMES,
  PRIMARY,
  SELECTED_BG,
  TEXT_SUB,
  WEEK_DAYS
} from '../common/Theme';

@Component
export struct DayChips {
  @Prop selectedDays: number[] = [];
  @Prop disabled: boolean = false;
  onToggle: (day: number) => void = (day: number) => {
  };

  build() {
    Row({ space: 6 }) {
      ForEach(WEEK_DAYS, (day: number, index: number) => {
        Text(DAY_NAMES[index])
          .fontSize(14)
          .fontColor(this.selectedDays.indexOf(day) >= 0 ? PRIMARY : TEXT_SUB)
          .backgroundColor(this.selectedDays.indexOf(day) >= 0 ? SELECTED_BG : CHIP_BG)
          .opacity(this.disabled ? 0.45 : 1)
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .borderRadius(18)
          .onClick(() => {
            if (!this.disabled) {
              this.onToggle(day);
            }
          })
      }, (day: number): string => `day_chip_${day}`)
    }
    .width('100%')
  }
}
