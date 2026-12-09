/**
 * 业务数据模型定义
 * 说明：本文件只放数据结构，不放业务计算，方便 RuleEngine 与测试直接引用。
 */

/** 可控设备类型 */
export enum DeviceType {
  AC = 'AC',
  HUMIDIFIER = 'HUMIDIFIER',
  LIGHT = 'LIGHT',
  CURTAIN = 'CURTAIN',
  FAN = 'FAN'
}

/** 设备可被规则改写的属性名 */
export class AttrKey {
  static readonly POWER: string = 'power';
  static readonly LEVEL: string = 'level';
  static readonly TEMPERATURE: string = 'temperature';
  static readonly OPEN_RATIO: string = 'openRatio';
}

/** 环境数据的字段名 */
export class EnvKey {
  static readonly TEMPERATURE: string = 'temperature';
  static readonly HUMIDITY: string = 'humidity';
  static readonly LIGHT: string = 'light';
  static readonly PRESENCE: string = 'presence';
}

/** 逻辑运算符 */
export class Logic {
  static readonly AND: string = 'AND';
  static readonly OR: string = 'OR';
}

/** 一台设备。用一个类装下全部属性，避免 Map 序列化的麻烦 */
export class Device {
  id: string = '';
  name: string = '';
  type: DeviceType = DeviceType.LIGHT;
  power: boolean = false;
  /** 亮度 / 风速 / 加湿档位，0-100 */
  level: number = 0;
  /** 空调设定温度，16-30 */
  temperature: number = 26;
  /** 窗帘开合度，0-100 */
  openRatio: number = 0;

  constructor(id: string, name: string, type: DeviceType) {
    this.id = id;
    this.name = name;
    this.type = type;
  }

  copy(): Device {
    const d: Device = new Device(this.id, this.name, this.type);
    d.power = this.power;
    d.level = this.level;
    d.temperature = this.temperature;
    d.openRatio = this.openRatio;
    return d;
  }
}

/** 模拟环境。presence 表示宿舍里有没有人 */
export class Environment {
  temperature: number = 26;
  humidity: number = 55;
  light: number = 300;
  presence: boolean = true;

  constructor(temperature: number, humidity: number, light: number, presence: boolean) {
    this.temperature = temperature;
    this.humidity = humidity;
    this.light = light;
    this.presence = presence;
  }

  copy(): Environment {
    return new Environment(this.temperature, this.humidity, this.light, this.presence);
  }
}

/** 单个触发条件，例如“温度 > 28” */
export class Condition {
  field: string = EnvKey.TEMPERATURE;
  op: string = '>';
  value: number = 0;

  constructor(field: string, op: string, value: number) {
    this.field = field;
    this.op = op;
    this.value = value;
  }
}

/** 单个设备动作，例如“把加湿器功率设为 60” */
export class Action {
  deviceId: string = '';
  attr: string = AttrKey.POWER;
  value: number = 1;

  constructor(deviceId: string, attr: string, value: number) {
    this.deviceId = deviceId;
    this.attr = attr;
    this.value = value;
  }
}

/** 一条联动规则 */
export class Rule {
  id: string = '';
  name: string = '';
  enabled: boolean = true;
  /** 优先级，数字越大越先执行 */
  priority: number = 1;
  logic: string = Logic.AND;
  conditions: Condition[] = [];
  actions: Action[] = [];
  /** 创建序号，优先级相同时用来定先后 */
  order: number = 0;

  constructor(id: string, name: string) {
    this.id = id;
    this.name = name;
  }
}

/** 环境场景，例如“盛夏午后” */
export class Scenario {
  id: string = '';
  name: string = '';
  environment: Environment = new Environment(26, 55, 300, true);

  constructor(id: string, name: string, environment: Environment) {
    this.id = id;
    this.name = name;
    this.environment = environment;
  }
}

/** 一条冲突记录：某条规则想改这个属性，但被别的规则占了 */
export class ConflictRecord {
  deviceId: string = '';
  deviceName: string = '';
  attr: string = '';
  winnerRuleId: string = '';
  winnerRuleName: string = '';
  loserRuleId: string = '';
  loserRuleName: string = '';
}

/** 一次设备属性变化 */
export class DeviceChange {
  deviceId: string = '';
  deviceName: string = '';
  attr: string = '';
  before: string = '';
  after: string = '';
}

/** 执行日志 */
export class ExecutionLog {
  seq: number = 0;
  ruleId: string = '';
  ruleName: string = '';
  priority: number = 0;
  conditionText: string = '';
  actionText: string = '';
  changeText: string = '';
  time: string = '';
}

/** 一次联动执行的整体结果 */
export class RunResult {
  devices: Device[] = [];
  logs: ExecutionLog[] = [];
  conflicts: ConflictRecord[] = [];
  triggeredCount: number = 0;
  changedCount: number = 0;
}
