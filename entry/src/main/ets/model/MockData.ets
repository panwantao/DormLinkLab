import { Action, AttrKey, Condition, Device, DeviceType, EnvKey, Environment, Logic, Rule, Scenario } from './Types';

/**
 * 首次启动时写入的演示数据（Mock）。
 * 规则数量、设备数量都按作业要求来：5 台设备（4 类以上）、6 条规则（含 1 条双条件）、3 组环境场景。
 */
export class MockData {

  static defaultEnvironment(): Environment {
    return new Environment(26, 55, 300, true);
  }

  static seedDevices(): Device[] {
    const ac: Device = new Device('dev_ac', '空调', DeviceType.AC);
    ac.power = false;
    ac.temperature = 26;

    const hum: Device = new Device('dev_hum', '加湿器', DeviceType.HUMIDIFIER);
    hum.power = false;
    hum.level = 0;

    const light: Device = new Device('dev_light', '主灯', DeviceType.LIGHT);
    light.power = false;
    light.level = 60;

    const curtain: Device = new Device('dev_curtain', '窗帘', DeviceType.CURTAIN);
    curtain.openRatio = 0;

    const fan: Device = new Device('dev_fan', '排风扇', DeviceType.FAN);
    fan.power = false;
    fan.level = 0;

    return [ac, hum, light, curtain, fan];
  }

  static seedRules(): Rule[] {
    const r1: Rule = new Rule('rule_hot_cool', '高温制冷');
    r1.priority = 8;
    r1.order = 1;
    r1.logic = Logic.AND;
    r1.conditions = [new Condition(EnvKey.TEMPERATURE, '>', 28)];
    r1.actions = [new Action('dev_ac', AttrKey.POWER, 1), new Action('dev_ac', AttrKey.TEMPERATURE, 24)];

    const r2: Rule = new Rule('rule_dry_humidify', '干燥加湿');
    r2.priority = 6;
    r2.order = 2;
    r2.conditions = [new Condition(EnvKey.HUMIDITY, '<', 40)];
    r2.actions = [new Action('dev_hum', AttrKey.POWER, 1), new Action('dev_hum', AttrKey.LEVEL, 60)];

    const r3: Rule = new Rule('rule_presence_light', '回宿舍开灯');
    r3.priority = 5;
    r3.order = 3;
    r3.conditions = [new Condition(EnvKey.PRESENCE, '==', 1)];
    r3.actions = [new Action('dev_light', AttrKey.POWER, 1), new Action('dev_light', AttrKey.LEVEL, 80)];

    const r4: Rule = new Rule('rule_bright_off', '强光护眼关灯');
    r4.priority = 9;
    r4.order = 4;
    r4.conditions = [new Condition(EnvKey.LIGHT, '>', 800)];
    r4.actions = [new Action('dev_light', AttrKey.POWER, 0)];

    const r5: Rule = new Rule('rule_stuffy_fan', '闷热换气');
    r5.priority = 7;
    r5.order = 5;
    r5.logic = Logic.AND;
    r5.conditions = [new Condition(EnvKey.TEMPERATURE, '>', 26), new Condition(EnvKey.HUMIDITY, '>', 70)];
    r5.actions = [new Action('dev_fan', AttrKey.POWER, 1), new Action('dev_fan', AttrKey.LEVEL, 80)];

    const r6: Rule = new Rule('rule_dark_curtain', '天黑拉帘');
    r6.priority = 4;
    r6.order = 6;
    r6.conditions = [new Condition(EnvKey.LIGHT, '<', 50)];
    r6.actions = [new Action('dev_curtain', AttrKey.OPEN_RATIO, 10)];

    return [r1, r2, r3, r4, r5, r6];
  }

  static seedScenarios(): Scenario[] {
    const s1: Scenario = new Scenario('sc_noon', '盛夏午后', new Environment(34, 32, 900, true));
    const s2: Scenario = new Scenario('sc_rainy', '梅雨深夜', new Environment(25, 88, 40, true));
    const s3: Scenario = new Scenario('sc_empty', '宿舍无人', new Environment(22, 50, 120, false));
    return [s1, s2, s3];
  }
}
