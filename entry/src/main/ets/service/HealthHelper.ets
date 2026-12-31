import { healthStore } from '@kit.HealthServiceKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'HealthHelper';

export class HealthHelper {
  static isSupported(): boolean {
    return canIUse('SystemCapability.Health.HealthStore');
  }

  static async init(context: common.UIAbilityContext): Promise<void> {
    if (!HealthHelper.isSupported()) {
      return;
    }
    try {
      await healthStore.init(context);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(0x0000, TAG, 'init failed: %{public}d %{public}s', err.code, err.message);
    }
  }

  static async requestAuth(context: common.UIAbilityContext): Promise<string> {
    if (!HealthHelper.isSupported()) {
      return '当前设备不支持运动健康数据服务';
    }
    const request: healthStore.AuthorizationRequest = {
      readDataTypes: [healthStore.samplePointHelper.dailyActivities.DATA_TYPE],
      writeDataTypes: []
    };
    try {
      const response: healthStore.AuthorizationResponse =
        await healthStore.requestAuthorizations(context, request);
      if (response.readDataTypes !== undefined && response.readDataTypes.length > 0) {
        return '已连接运动健康，授权读取日常活动数据';
      }
      return '未获得日常活动数据读取授权';
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(0x0000, TAG, 'requestAuthorizations failed: %{public}d %{public}s', err.code, err.message);
      return `连接失败（${err.code}）：${err.message}`;
    }
  }

  static async hasAuth(): Promise<boolean> {
    if (!HealthHelper.isSupported()) {
      return false;
    }
    const request: healthStore.AuthorizationRequest = {
      readDataTypes: [healthStore.samplePointHelper.dailyActivities.DATA_TYPE],
      writeDataTypes: []
    };
    try {
      const response: healthStore.AuthorizationResponse = await healthStore.getAuthorizations(request);
      return response.readDataTypes !== undefined && response.readDataTypes.length > 0;
    } catch (error) {
      return false;
    }
  }

  static async readTodaySteps(): Promise<number> {
    if (!HealthHelper.isSupported()) {
      return 0;
    }
    const now: Date = new Date();
    const startOfDay: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 0, 0, 0);
    const request: healthStore.SamplePointReadRequest = {
      samplePointDataType: healthStore.samplePointHelper.dailyActivities.DATA_TYPE,
      startTime: startOfDay.getTime(),
      endTime: now.getTime()
    };
    try {
      const points: healthStore.samplePointHelper.dailyActivities.Model[] =
        await healthStore.readData<healthStore.samplePointHelper.dailyActivities.Model>(request);
      let total: number = 0;
      for (let i = 0; i < points.length; i++) {
        const step: number = Number(points[i].fields.step);
        if (!isNaN(step) && step > 0) {
          total += step;
        }
      }
      return Math.floor(total);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(0x0000, TAG, 'readData failed: %{public}d %{public}s', err.code, err.message);
      return -1;
    }
  }
}
