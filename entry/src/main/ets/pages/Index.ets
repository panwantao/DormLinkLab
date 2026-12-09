import { router, promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { AppStore } from '../model/AppStore';
import { RuleEngine } from '../model/RuleEngine';
import {
  Action,
  Condition,
  ConflictRecord,
  Device,
  DeviceType,
  EnvKey,
  Environment,
  ExecutionLog,
  Rule,
  RunResult,
  Scenario
} from '../model/Types';

@Entry
@Component
struct Index {
  @State devices: Device[] = [];
  @State rules: Rule[] = [];
  @State scenarios: Scenario[] = [];
  @State logs: ExecutionLog[] = [];
  @State conflicts: ConflictRecord[] = [];
  @State temperature: number = 26;
  @State humidity: number = 55;
  @State light: number = 300;
  @State presence: boolean = true;
  @State curTab: number = 0;
  @State summary: string = '还没有执行过联动，先调一下左边的环境，再点“执行联动”。';

  private store: AppStore = AppStore.get();

  aboutToAppear(): void {
    this.bootstrap();
  }

  onPageShow(): void {
    // 从规则编辑页返回时要把规则表重新拿一遍
    if (this.store.devices.length > 0) {
      this.syncFromStore();
    }
  }

  async bootstrap(): Promise<void> {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    await this.store.init(context);
    this.syncFromStore();
  }

  syncFromStore(): void {
    this.devices = this.store.devices.slice(0);
    this.rules = this.store.rules.slice(0);
    this.scenarios = this.store.scenarios.slice(0);
    this.logs = this.store.logs.slice(0);
    this.temperature = this.store.environment.temperature;
    this.humidity = this.store.environment.humidity;
    this.light = this.store.environment.light;
    this.presence = this.store.environment.presence;
  }

  persist(): void {
    this.store.devices = this.devices;
    this.store.environment = new Environment(this.temperature, this.humidity, this.light, this.presence);
    this.store.save();
  }

  nowText(): string {
    const d: Date = new Date();
    const pad = (n: number): string => {
      return n < 10 ? '0' + n.toString() : n.toString();
    };
    return pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + ' ' + pad(d.getHours()) + ':' + pad(d.getMinutes()) +
      ':' + pad(d.getSeconds());
  }

  deviceTypeLabel(type: DeviceType): string {
    if (type === DeviceType.AC) {
      return '空调';
    } else if (type === DeviceType.HUMIDIFIER) {
      return '加湿器';
    } else if (type === DeviceType.LIGHT) {
      return '灯光';
    } else if (type === DeviceType.CURTAIN) {
      return '窗帘';
    }
    return '排风';
  }

  deviceStateText(device: Device): string {
    if (device.type === DeviceType.AC) {
      return device.power ? '制冷中 · ' + device.temperature.toString() + '℃' : '已关闭';
    } else if (device.type === DeviceType.CURTAIN) {
      return '开合 ' + device.openRatio.toString() + '%';
    } else if (device.power) {
      return '运行中 · ' + device.level.toString() + '%';
    }
    return '已关闭';
  }

  togglePower(index: number): void {
    const next: Device[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const d: Device = this.devices[i].copy();
      if (i === index) {
        d.power = !d.power;
        if (d.power && d.level === 0) {
          d.level = 50;
        }
      }
      next.push(d);
    }
    this.devices = next;
    this.persist();
  }

  setLevel(index: number, value: number): void {
    const next: Device[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const d: Device = this.devices[i].copy();
      if (i === index) {
        d.level = value;
        d.power = value > 0;
      }
      next.push(d);
    }
    this.devices = next;
    this.persist();
  }

  setAcTemperature(index: number, delta: number): void {
    const next: Device[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const d: Device = this.devices[i].copy();
      if (i === index) {
        d.temperature = Math.min(30, Math.max(16, d.temperature + delta));
        d.power = true;
      }
      next.push(d);
    }
    this.devices = next;
    this.persist();
  }

  setOpenRatio(index: number, value: number): void {
    const next: Device[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const d: Device = this.devices[i].copy();
      if (i === index) {
        d.openRatio = value;
      }
      next.push(d);
    }
    this.devices = next;
    this.persist();
  }

  applyScenario(scenario: Scenario): void {
    this.temperature = scenario.environment.temperature;
    this.humidity = scenario.environment.humidity;
    this.light = scenario.environment.light;
    this.presence = scenario.environment.presence;
    this.persist();
    promptAction.showToast({ message: '已切换到场景：' + scenario.name });
  }

  saveCurrentAsScenario(): void {
    const id: string = 'sc_user_' + new Date().getTime().toString();
    const name: string = '自定义场景' + (this.scenarios.length + 1).toString();
    const env: Environment = new Environment(this.temperature, this.humidity, this.light, this.presence);
    const list: Scenario[] = this.scenarios.slice(0);
    list.push(new Scenario(id, name, env));
    this.scenarios = list;
    this.store.scenarios = list;
    this.store.save();
    promptAction.showToast({ message: '已保存当前环境为：' + name });
  }

  runLinkage(): void {
    const env: Environment = new Environment(this.temperature, this.humidity, this.light, this.presence);
    const result: RunResult = RuleEngine.runOnce(this.devices, this.rules, env, this.nowText());
    this.devices = result.devices;
    this.conflicts = result.conflicts;
    this.store.pushLogs(result.logs);
    this.logs = this.store.logs.slice(0);
    this.summary = '本次命中 ' + result.triggeredCount.toString() + ' 条规则，改动 ' +
      result.changedCount.toString() + ' 处设备属性，冲突 ' + result.conflicts.length.toString() + ' 处。';
    this.persist();
    if (result.triggeredCount === 0) {
      promptAction.showToast({ message: '当前环境没有规则被触发' });
    }
  }

  ruleSummary(rule: Rule): string {
    const parts: string[] = [];
    for (let i = 0; i < rule.conditions.length; i++) {
      const c: Condition = rule.conditions[i];
      if (c.field === EnvKey.PRESENCE) {
        parts.push('有人' + c.op + (c.value > 0 ? '1' : '0'));
      } else {
        parts.push(RuleEngine.envLabel(c.field) + c.op + c.value.toString() + RuleEngine.envUnit(c.field));
      }
    }
    const joiner: string = rule.logic === 'OR' ? ' 或 ' : ' 且 ';
    return parts.join(joiner);
  }

  actionSummary(rule: Rule): string {
    const parts: string[] = [];
    for (let i = 0; i < rule.actions.length; i++) {
      const a: Action = rule.actions[i];
      let deviceName: string = '未知设备';
      for (let j = 0; j < this.devices.length; j++) {
        if (this.devices[j].id === a.deviceId) {
          deviceName = this.devices[j].name;
        }
      }
      parts.push(deviceName + '·' + RuleEngine.attrLabel(a.attr) + '=' + a.value.toString());
    }
    return parts.join('，');
  }

  @Builder
  envRowTemp() {
    Row() {
      Text('温度  ' + this.temperature.toString() + '℃')
        .fontSize(14)
        .width(110)
        .fontColor('#1F2937')
      Slider({ value: this.temperature, min: 16, max: 38, step: 1, style: SliderStyle.OutSet })
        .layoutWeight(1)
        .selectedColor('#3B82F6')
        .onChange((v: number, mode: SliderChangeMode) => {
          this.temperature = Math.round(v);
          if (mode === SliderChangeMode.End) {
            this.persist();
          }
        })
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  envRowHumidity() {
    Row() {
      Text('湿度  ' + this.humidity.toString() + '%')
        .fontSize(14)
        .width(110)
        .fontColor('#1F2937')
      Slider({ value: this.humidity, min: 10, max: 95, step: 1, style: SliderStyle.OutSet })
        .layoutWeight(1)
        .selectedColor('#3B82F6')
        .onChange((v: number, mode: SliderChangeMode) => {
          this.humidity = Math.round(v);
          if (mode === SliderChangeMode.End) {
            this.persist();
          }
        })
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  envRowLight() {
    Row() {
      Text('光照  ' + this.light.toString() + 'lx')
        .fontSize(14)
        .width(110)
        .fontColor('#1F2937')
      Slider({ value: this.light, min: 0, max: 1200, step: 10, style: SliderStyle.OutSet })
        .layoutWeight(1)
        .selectedColor('#3B82F6')
        .onChange((v: number, mode: SliderChangeMode) => {
          this.light = Math.round(v);
          if (mode === SliderChangeMode.End) {
            this.persist();
          }
        })
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  deviceCard(device: Device, index: number) {
    Column({ space: 8 }) {
      Row() {
        Text(device.name)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
        Blank()
        Text(this.deviceTypeLabel(device.type))
          .fontSize(11)
          .fontColor('#2563EB')
          .backgroundColor('#DBEAFE')
          .borderRadius(8)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
      }
      .width('100%')

      Text(this.deviceStateText(device))
        .fontSize(12)
        .fontColor('#6B7280')
        .width('100%')

      if (device.type === DeviceType.AC) {
        Row({ space: 10 }) {
          Button('-')
            .width(36)
            .height(32)
            .fontSize(16)
            .backgroundColor('#E5E7EB')
            .fontColor('#111827')
            .onClick(() => this.setAcTemperature(index, -1))
          Text(device.temperature.toString() + '℃')
            .fontSize(16)
            .width(56)
            .textAlign(TextAlign.Center)
          Button('+')
            .width(36)
            .height(32)
            .fontSize(16)
            .backgroundColor('#E5E7EB')
            .fontColor('#111827')
            .onClick(() => this.setAcTemperature(index, 1))
          Blank()
          Toggle({ type: ToggleType.Switch, isOn: device.power })
            .onChange(() => this.togglePower(index))
        }
        .width('100%')
      } else if (device.type === DeviceType.CURTAIN) {
        Slider({ value: device.openRatio, min: 0, max: 100, step: 5, style: SliderStyle.OutSet })
          .width('100%')
          .selectedColor('#F59E0B')
          .onChange((v: number, mode: SliderChangeMode) => {
            this.setOpenRatio(index, v);
          })
      } else {
        Row({ space: 10 }) {
          Slider({ value: device.level, min: 0, max: 100, step: 5, style: SliderStyle.OutSet })
            .layoutWeight(1)
            .selectedColor('#10B981')
            .onChange((v: number, mode: SliderChangeMode) => {
              this.setLevel(index, v);
            })
          Toggle({ type: ToggleType.Switch, isOn: device.power })
            .onChange(() => this.togglePower(index))
        }
        .width('100%')
      }
    }
    .width('48%')
    .padding(12)
    .backgroundColor(Color.White)
    .borderRadius(12)
    .border({ width: 1, color: '#E5E7EB' })
  }

  @Builder
  consoleTab() {
    Scroll() {
      Column({ space: 12 }) {
        Column({ space: 10 }) {
          Row() {
            Text('模拟环境')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
            Blank()
            Button('存为场景')
              .height(28)
              .fontSize(12)
              .backgroundColor('#EEF2FF')
              .fontColor('#4338CA')
              .onClick(() => this.saveCurrentAsScenario())
          }
          .width('100%')

          this.envRowTemp()
          this.envRowHumidity()
          this.envRowLight()
          Row() {
            Text('宿舍有人')
              .fontSize(14)
            Blank()
            Toggle({ type: ToggleType.Switch, isOn: this.presence })
              .onChange((isOn: boolean) => {
                this.presence = isOn;
                this.persist();
              })
          }
          .width('100%')

          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.scenarios, (item: Scenario) => {
                Button(item.name)
                  .height(30)
                  .fontSize(12)
                  .backgroundColor('#F3F4F6')
                  .fontColor('#374151')
                  .onClick(() => this.applyScenario(item))
              }, (item: Scenario) => item.id)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#F9FAFB')
        .borderRadius(12)

        Row({ space: 10 }) {
          Button('执行联动')
            .layoutWeight(1)
            .height(42)
            .fontSize(16)
            .backgroundColor('#2563EB')
            .onClick(() => this.runLinkage())
          Button('恢复默认')
            .height(42)
            .fontSize(14)
            .backgroundColor('#FEE2E2')
            .fontColor('#B91C1C')
            .onClick(() => {
              this.store.resetToDefault();
              this.store.save();
              this.syncFromStore();
              this.summary = '已恢复成初始的设备和规则。';
            })
        }
        .width('100%')

        Column({ space: 6 }) {
          Text('上次执行结果')
            .fontSize(12)
            .fontColor('#6B7280')
            .width('100%')
          Text(this.summary)
            .fontSize(13)
            .fontColor('#111827')
            .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#EFF6FF')
        .borderRadius(10)

        if (this.conflicts.length > 0) {
          Column({ space: 6 }) {
            Text('冲突处理（高优先级先执行，同级按创建顺序）')
              .fontSize(12)
              .fontColor('#B45309')
              .width('100%')
            ForEach(this.conflicts, (item: ConflictRecord) => {
              Text('《' + item.loserRuleName + '》想控制' + item.deviceName + '的' +
                RuleEngine.attrLabel(item.attr) + '，被《' + item.winnerRuleName + '》抢先，本条未生效')
                .fontSize(12)
                .fontColor('#92400E')
                .width('100%')
            }, (item: ConflictRecord, index: number) => item.loserRuleId + item.attr + index.toString())
          }
          .width('100%')
          .padding(12)
          .backgroundColor('#FFFBEB')
          .borderRadius(10)
        }

        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
          ForEach(this.devices, (device: Device, index: number) => {
            this.deviceCard(device, index)
          }, (device: Device) => device.id + device.power.toString() + device.level.toString() +
            device.temperature.toString() + device.openRatio.toString())
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F3F4F6')
  }

  @Builder
  ruleTab() {
    Column() {
      Row() {
        Text('联动规则（' + this.rules.length.toString() + ' 条）')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
        Blank()
        Button('+ 新建规则')
          .height(32)
          .fontSize(13)
          .backgroundColor('#2563EB')
          .onClick(() => {
            router.pushUrl({ url: 'pages/RuleEditPage', params: { ruleId: '' } });
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 12, bottom: 8 })

      List({ space: 8 }) {
        ForEach(this.rules, (rule: Rule) => {
          ListItem() {
            Column({ space: 6 }) {
              Row() {
                Text(rule.name)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(rule.enabled ? '#111827' : '#9CA3AF')
                Blank()
                Text('优先级 ' + rule.priority.toString())
                  .fontSize(11)
                  .fontColor('#6B7280')
                Toggle({ type: ToggleType.Switch, isOn: rule.enabled })
                  .onChange((isOn: boolean) => {
                    this.store.setRuleEnabled(rule.id, isOn);
                    this.store.save();
                    this.rules = this.store.rules.slice(0);
                  })
              }
              .width('100%')

              Text('当 ' + this.ruleSummary(rule))
                .fontSize(12)
                .fontColor('#4B5563')
                .width('100%')
              Text('则 ' + this.actionSummary(rule))
                .fontSize(12)
                .fontColor('#2563EB')
                .width('100%')

              Row({ space: 10 }) {
                Button('编辑')
                  .height(28)
                  .fontSize(12)
                  .backgroundColor('#F3F4F6')
                  .fontColor('#374151')
                  .onClick(() => {
                    router.pushUrl({ url: 'pages/RuleEditPage', params: { ruleId: rule.id } });
                  })
                Button('删除')
                  .height(28)
                  .fontSize(12)
                  .backgroundColor('#FEF2F2')
                  .fontColor('#B91C1C')
                  .onClick(() => {
                    this.store.deleteRule(rule.id);
                    this.store.save();
                    this.rules = this.store.rules.slice(0);
                  })
                Blank()
              }
              .width('100%')
            }
            .width('100%')
            .padding(12)
            .backgroundColor(Color.White)
            .borderRadius(12)
            .border({ width: 1, color: '#E5E7EB' })
          }
        }, (rule: Rule) => rule.id + rule.enabled.toString() + rule.priority.toString())
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 12, right: 12, bottom: 12 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F3F4F6')
  }

  @Builder
  logTab() {
    Column() {
      Row() {
        Text('执行日志（最近 ' + this.logs.length.toString() + ' 条）')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
        Blank()
        Button('清空')
          .height(28)
          .fontSize(12)
          .backgroundColor('#F3F4F6')
          .fontColor('#374151')
          .onClick(() => {
            this.store.clearLogs();
            this.store.save();
            this.logs = [];
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 12, bottom: 8 })

      if (this.logs.length === 0) {
        Text('还没有日志，去控制台点一次“执行联动”吧。')
          .fontSize(13)
          .fontColor('#9CA3AF')
          .margin({ top: 40 })
      } else {
        List({ space: 8 }) {
          ForEach(this.logs, (log: ExecutionLog) => {
            ListItem() {
              Column({ space: 4 }) {
                Row() {
                  Text('#' + log.seq.toString() + '  ' + log.ruleName)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                  Blank()
                  Text('P' + log.priority.toString() + ' · ' + log.time)
                    .fontSize(11)
                    .fontColor('#9CA3AF')
                }
                .width('100%')
                Text('条件：' + log.conditionText)
                  .fontSize(12)
                  .fontColor('#4B5563')
                  .width('100%')
                Text('动作：' + log.actionText)
                  .fontSize(12)
                  .fontColor('#059669')
                  .width('100%')
              }
              .width('100%')
              .padding(10)
              .backgroundColor(Color.White)
              .borderRadius(10)
              .border({ width: 1, color: '#E5E7EB' })
            }
          }, (log: ExecutionLog, index: number) => log.time + log.ruleId + index.toString())
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 12 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F3F4F6')
  }

  build() {
    Column() {
      Row() {
        Text('宿联工坊')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
        Blank()
        Text('DormLink Lab')
          .fontSize(12)
          .fontColor('#9CA3AF')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })

      Tabs({ barPosition: BarPosition.Start, index: this.curTab }) {
        TabContent() {
          this.consoleTab()
        }
        .tabBar('控制台')

        TabContent() {
          this.ruleTab()
        }
        .tabBar('规则')

        TabContent() {
          this.logTab()
        }
        .tabBar('日志')
      }
      .barMode(BarMode.Fixed)
      .onChange((index: number) => {
        this.curTab = index;
      })
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}


