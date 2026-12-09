import { router, promptAction } from '@kit.ArkUI';
import { AppStore } from '../model/AppStore';
import { RuleEngine } from '../model/RuleEngine';
import {
  Action,
  AttrKey,
  Condition,
  Device,
  DeviceType,
  EnvKey,
  Logic,
  Rule
} from '../model/Types';

class EditParams {
  ruleId: string = '';
}

@Entry
@Component
struct RuleEditPage {
  @State ruleName: string = '';
  @State priority: number = 5;
  @State logic: string = Logic.AND;
  @State conditions: Condition[] = [];
  @State actions: Action[] = [];
  @State devices: Device[] = [];
  @State errors: string[] = [];

  private ruleId: string = '';
  private store: AppStore = AppStore.get();

  private fieldKeys: string[] = [EnvKey.TEMPERATURE, EnvKey.HUMIDITY, EnvKey.LIGHT, EnvKey.PRESENCE];
  private fieldLabels: string[] = ['温度', '湿度', '光照', '有人'];
  private opKeys: string[] = ['>', '>=', '<', '<=', '==', '!='];

  aboutToAppear(): void {
    this.devices = this.store.devices.slice(0);
    const params: EditParams = router.getParams() as EditParams;
    if (params !== undefined && params.ruleId !== undefined && params.ruleId.length > 0) {
      this.ruleId = params.ruleId;
      const rule: Rule | null = this.store.findRule(this.ruleId);
      if (rule !== null) {
        this.ruleName = rule.name;
        this.priority = rule.priority;
        this.logic = rule.logic;
        const conds: Condition[] = [];
        for (let i = 0; i < rule.conditions.length; i++) {
          const c: Condition = rule.conditions[i];
          conds.push(new Condition(c.field, c.op, c.value));
        }
        this.conditions = conds;
        const acts: Action[] = [];
        for (let i = 0; i < rule.actions.length; i++) {
          const a: Action = rule.actions[i];
          acts.push(new Action(a.deviceId, a.attr, a.value));
        }
        this.actions = acts;
      }
    }
    if (this.conditions.length === 0) {
      this.conditions = [new Condition(EnvKey.TEMPERATURE, '>', 28)];
    }
    if (this.actions.length === 0 && this.devices.length > 0) {
      this.actions = [new Action(this.devices[0].id, AttrKey.POWER, 1)];
    }
  }

  fieldIndex(field: string): number {
    for (let i = 0; i < this.fieldKeys.length; i++) {
      if (this.fieldKeys[i] === field) {
        return i;
      }
    }
    return 0;
  }

  fieldLabel(field: string): string {
    return this.fieldLabels[this.fieldIndex(field)];
  }

  fieldOptions(): SelectOption[] {
    const opts: SelectOption[] = [];
    for (let i = 0; i < this.fieldLabels.length; i++) {
      const o: SelectOption = { value: this.fieldLabels[i] };
      opts.push(o);
    }
    return opts;
  }

  opOptions(): SelectOption[] {
    const opts: SelectOption[] = [];
    for (let i = 0; i < this.opKeys.length; i++) {
      const o: SelectOption = { value: this.opKeys[i] };
      opts.push(o);
    }
    return opts;
  }

  deviceOptions(): SelectOption[] {
    const opts: SelectOption[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const o: SelectOption = { value: this.devices[i].name };
      opts.push(o);
    }
    return opts;
  }

  deviceIndex(deviceId: string): number {
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].id === deviceId) {
        return i;
      }
    }
    return 0;
  }

  deviceName(deviceId: string): string {
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].id === deviceId) {
        return this.devices[i].name;
      }
    }
    return '请选择设备';
  }

  /** 不同设备能改的属性不一样，这里按类型给出可选属性 */
  attrKeysOf(deviceId: string): string[] {
    let type: DeviceType = DeviceType.LIGHT;
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].id === deviceId) {
        type = this.devices[i].type;
      }
    }
    if (type === DeviceType.AC) {
      return [AttrKey.POWER, AttrKey.TEMPERATURE];
    } else if (type === DeviceType.CURTAIN) {
      return [AttrKey.OPEN_RATIO];
    }
    return [AttrKey.POWER, AttrKey.LEVEL];
  }

  attrOptions(deviceId: string): SelectOption[] {
    const keys: string[] = this.attrKeysOf(deviceId);
    const opts: SelectOption[] = [];
    for (let i = 0; i < keys.length; i++) {
      const o: SelectOption = { value: RuleEngine.attrLabel(keys[i]) };
      opts.push(o);
    }
    return opts;
  }

  attrIndexOf(deviceId: string, attr: string): number {
    const keys: string[] = this.attrKeysOf(deviceId);
    for (let i = 0; i < keys.length; i++) {
      if (keys[i] === attr) {
        return i;
      }
    }
    return 0;
  }

  attrLabelOf(deviceId: string, attr: string): string {
    return RuleEngine.attrLabel(this.attrKeysOf(deviceId)[this.attrIndexOf(deviceId, attr)]);
  }

  updateCondition(index: number, field: string, op: string, value: number): void {
    const list: Condition[] = this.conditions.slice(0);
    list[index] = new Condition(field, op, value);
    this.conditions = list;
  }

  updateAction(index: number, deviceId: string, attr: string, value: number): void {
    const list: Action[] = this.actions.slice(0);
    list[index] = new Action(deviceId, attr, value);
    this.actions = list;
  }

  addCondition(): void {
    if (this.conditions.length >= 3) {
      promptAction.showToast({ message: '最多 3 个条件就够了' });
      return;
    }
    const list: Condition[] = this.conditions.slice(0);
    list.push(new Condition(EnvKey.TEMPERATURE, '>', 26));
    this.conditions = list;
  }

  addAction(): void {
    if (this.devices.length === 0) {
      return;
    }
    const list: Action[] = this.actions.slice(0);
    list.push(new Action(this.devices[0].id, AttrKey.POWER, 1));
    this.actions = list;
  }

  save(): void {
    const rule: Rule = new Rule(this.ruleId.length > 0 ? this.ruleId : 'rule_' + new Date().getTime().toString(),
      this.ruleName);
    rule.priority = this.priority;
    rule.logic = this.logic;
    rule.enabled = true;
    rule.conditions = this.conditions;
    rule.actions = this.actions;

    const old: Rule | null = this.ruleId.length > 0 ? this.store.findRule(this.ruleId) : null;
    if (old !== null) {
      rule.order = old.order;
      rule.enabled = old.enabled;
    }

    const check: string[] = RuleEngine.validateRule(rule, this.devices);
    this.errors = check;
    if (check.length > 0) {
      promptAction.showToast({ message: '规则还没填完整，看下面的提示' });
      return;
    }
    this.store.replaceRule(rule);
    this.store.save();
    promptAction.showToast({ message: '规则已保存' });
    router.back();
  }

  @Builder
  conditionCard(cond: Condition, index: number) {
    Column({ space: 8 }) {
      Row() {
        Text('条件 ' + (index + 1).toString())
          .fontSize(13)
          .fontColor('#6B7280')
        Blank()
        if (this.conditions.length > 1) {
          Button('删除')
            .height(24)
            .fontSize(11)
            .backgroundColor('#FEF2F2')
            .fontColor('#B91C1C')
            .onClick(() => {
              const list: Condition[] = this.conditions.slice(0);
              list.splice(index, 1);
              this.conditions = list;
            })
        }
      }
      .width('100%')

      Row({ space: 8 }) {
        Select(this.fieldOptions())
          .selected(this.fieldIndex(cond.field))
          .value(this.fieldLabel(cond.field))
          .font({ size: 13 })
          .onSelect((i: number) => {
            this.updateCondition(index, this.fieldKeys[i], cond.op, cond.value);
          })
        Select(this.opOptions())
          .selected(this.opKeys.indexOf(cond.op) < 0 ? 0 : this.opKeys.indexOf(cond.op))
          .value(cond.op)
          .font({ size: 13 })
          .onSelect((i: number) => {
            this.updateCondition(index, cond.field, this.opKeys[i], cond.value);
          })
        TextInput({ text: cond.value.toString() })
          .type(InputType.Number)
          .width(80)
          .height(34)
          .fontSize(13)
          .onChange((text: string) => {
            const v: number = parseFloat(text);
            this.updateCondition(index, cond.field, cond.op, v);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(10)
    .backgroundColor('#F9FAFB')
    .borderRadius(10)
  }

  @Builder
  actionCard(act: Action, index: number) {
    Column({ space: 8 }) {
      Row() {
        Text('动作 ' + (index + 1).toString())
          .fontSize(13)
          .fontColor('#6B7280')
        Blank()
        if (this.actions.length > 1) {
          Button('删除')
            .height(24)
            .fontSize(11)
            .backgroundColor('#FEF2F2')
            .fontColor('#B91C1C')
            .onClick(() => {
              const list: Action[] = this.actions.slice(0);
              list.splice(index, 1);
              this.actions = list;
            })
        }
      }
      .width('100%')

      Row({ space: 8 }) {
        Select(this.deviceOptions())
          .selected(this.deviceIndex(act.deviceId))
          .value(this.deviceName(act.deviceId))
          .font({ size: 13 })
          .onSelect((i: number) => {
            const dev: Device = this.devices[i];
            const keys: string[] = this.attrKeysOf(dev.id);
            this.updateAction(index, dev.id, keys[0], act.value);
          })
        Select(this.attrOptions(act.deviceId))
          .selected(this.attrIndexOf(act.deviceId, act.attr))
          .value(this.attrLabelOf(act.deviceId, act.attr))
          .font({ size: 13 })
          .onSelect((i: number) => {
            const keys: string[] = this.attrKeysOf(act.deviceId);
            const attr: string = keys[i];
            const v: number = attr === AttrKey.TEMPERATURE ? 24 : (attr === AttrKey.OPEN_RATIO ? 50 : 1);
            this.updateAction(index, act.deviceId, attr, v);
          })
        TextInput({ text: act.value.toString() })
          .type(InputType.Number)
          .width(70)
          .height(34)
          .fontSize(13)
          .onChange((text: string) => {
            const v: number = parseFloat(text);
            this.updateAction(index, act.deviceId, act.attr, v);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(10)
    .backgroundColor('#F9FAFB')
    .borderRadius(10)
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Button('返回')
          .height(30)
          .fontSize(12)
          .backgroundColor('#F3F4F6')
          .fontColor('#374151')
          .onClick(() => router.back())
        Text(this.ruleId.length > 0 ? '编辑规则' : '新建规则')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
        Blank()
        Button('保存')
          .height(30)
          .fontSize(12)
          .backgroundColor('#2563EB')
          .onClick(() => this.save())
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 12, bottom: 8 })

      Scroll() {
        Column({ space: 12 }) {
          Column({ space: 6 }) {
            Text('规则名称')
              .fontSize(12)
              .fontColor('#6B7280')
              .width('100%')
            TextInput({ text: this.ruleName, placeholder: '例如：高温制冷' })
              .fontSize(14)
              .onChange((text: string) => {
                this.ruleName = text;
              })
          }
          .width('100%')

          Row({ space: 10 }) {
            Text('优先级（0-99）')
              .fontSize(13)
              .fontColor('#4B5563')
            TextInput({ text: this.priority.toString() })
              .type(InputType.Number)
              .width(70)
              .height(34)
              .fontSize(13)
              .onChange((text: string) => {
                const v: number = parseInt(text);
                this.priority = (v !== v) ? 0 : v;
              })
            Blank()
          }
          .width('100%')

          Row({ space: 8 }) {
            Text('条件关系')
              .fontSize(13)
              .fontColor('#4B5563')
            Button('全部满足（且）')
              .height(30)
              .fontSize(12)
              .backgroundColor(this.logic === Logic.AND ? '#2563EB' : '#F3F4F6')
              .fontColor(this.logic === Logic.AND ? '#FFFFFF' : '#374151')
              .onClick(() => {
                this.logic = Logic.AND;
              })
            Button('任一满足（或）')
              .height(30)
              .fontSize(12)
              .backgroundColor(this.logic === Logic.OR ? '#2563EB' : '#F3F4F6')
              .fontColor(this.logic === Logic.OR ? '#FFFFFF' : '#374151')
              .onClick(() => {
                this.logic = Logic.OR;
              })
          }
          .width('100%')

          Column({ space: 8 }) {
            Row() {
              Text('触发条件')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
              Blank()
              Button('+ 加条件')
                .height(26)
                .fontSize(11)
                .backgroundColor('#EEF2FF')
                .fontColor('#4338CA')
                .onClick(() => this.addCondition())
            }
            .width('100%')

            ForEach(this.conditions, (cond: Condition, index: number) => {
              this.conditionCard(cond, index)
            }, (cond: Condition, index: number) => index.toString() + cond.field + cond.op)
          }
          .width('100%')

          Column({ space: 8 }) {
            Row() {
              Text('执行动作')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
              Blank()
              Button('+ 加动作')
                .height(26)
                .fontSize(11)
                .backgroundColor('#ECFDF5')
                .fontColor('#047857')
                .onClick(() => this.addAction())
            }
            .width('100%')

            ForEach(this.actions, (act: Action, index: number) => {
              this.actionCard(act, index)
            }, (act: Action, index: number) => index.toString() + act.deviceId + act.attr)
          }
          .width('100%')

          if (this.errors.length > 0) {
            Column({ space: 4 }) {
              ForEach(this.errors, (msg: string) => {
                Text('· ' + msg)
                  .fontSize(12)
                  .fontColor('#B91C1C')
                  .width('100%')
              }, (msg: string, index: number) => index.toString() + msg)
            }
            .width('100%')
            .padding(10)
            .backgroundColor('#FEF2F2')
            .borderRadius(8)
          }

          Text('说明：同一条规则里多个动作会按顺序执行；不同规则想改同一个设备的同一个属性时，优先级高的先执行，同优先级按创建顺序。')
            .fontSize(11)
            .fontColor('#9CA3AF')
            .width('100%')
        }
        .width('100%')
        .padding(14)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}
