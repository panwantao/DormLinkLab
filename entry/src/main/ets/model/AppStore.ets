import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Action, Condition, Device, Environment, ExecutionLog, Rule, Scenario } from './Types';
import { MockData } from './MockData';

/**
 * 应用级数据仓库，单例。
 * 页面只跟它打交道，它负责：默认数据、内存缓存、Preferences 落盘、恢复。
 * 关键点是任何一次写操作都会 save()，这样杀进程再进来数据还在。
 */
class StoreSnapshot {
  version: number = 1;
  devices: Device[] = [];
  rules: Rule[] = [];
  scenarios: Scenario[] = [];
  environment: Environment = new Environment(26, 55, 300, true);
  logs: ExecutionLog[] = [];
  orderSeed: number = 0;
}

const PREF_NAME: string = 'dorm_link_lab';
const PREF_KEY: string = 'snapshot_v1';
const MAX_LOG: number = 50;

export class AppStore {
  private static instance: AppStore | null = null;

  devices: Device[] = [];
  rules: Rule[] = [];
  scenarios: Scenario[] = [];
  environment: Environment = MockData.defaultEnvironment();
  logs: ExecutionLog[] = [];
  orderSeed: number = 0;

  private pref: preferences.Preferences | null = null;
  private inited: boolean = false;

  static get(): AppStore {
    if (AppStore.instance === null) {
      AppStore.instance = new AppStore();
    }
    return AppStore.instance;
  }

  /** 打开数据库、读快照、没有就写默认数据 */
  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.inited) {
      return;
    }
    try {
      const options: preferences.Options = { name: PREF_NAME };
      this.pref = await preferences.getPreferences(context, options);
      const text: string = await this.pref.get(PREF_KEY, '') as string;
      if (text.length > 0) {
        this.loadFromJson(text);
      }
    } catch (err) {
      console.error('Preferences 打开失败，转用默认数据：' + JSON.stringify(err));
      this.pref = null;
    }
    if (this.devices.length === 0) {
      this.resetToDefault();
      await this.save();
    }
    this.inited = true;
  }

  resetToDefault(): void {
    this.devices = MockData.seedDevices();
    this.rules = MockData.seedRules();
    this.scenarios = MockData.seedScenarios();
    this.environment = MockData.defaultEnvironment();
    this.logs = [];
    this.orderSeed = this.rules.length;
  }

  private loadFromJson(text: string): void {
    try {
      const snap: StoreSnapshot = JSON.parse(text) as StoreSnapshot;
      if (snap.devices !== undefined) {
        this.devices = AppStore.reviveDevices(snap.devices);
      }
      if (snap.rules !== undefined) {
        this.rules = AppStore.reviveRules(snap.rules);
      }
      if (snap.scenarios !== undefined) {
        this.scenarios = AppStore.reviveScenarios(snap.scenarios);
      }
      if (snap.environment !== undefined) {
        this.environment = AppStore.reviveEnv(snap.environment);
      }
      if (snap.logs !== undefined) {
        this.logs = AppStore.reviveLogs(snap.logs);
      }
      this.orderSeed = snap.orderSeed === undefined ? this.rules.length : snap.orderSeed;
    } catch (err) {
      console.error('存档解析失败，按首次启动处理：' + JSON.stringify(err));
      this.devices = [];
    }
  }

  /**
   * JSON.parse 出来的只是“长得像 Device 的普通对象”，原型上的 copy() 之类方法全丢了。
   * 所以读档之后必须逐条还原成真正的类实例，否则一执行联动就会报 is not callable。
   */
  private static reviveEnv(raw: Environment): Environment {
    return new Environment(raw.temperature, raw.humidity, raw.light, raw.presence);
  }

  private static reviveDevices(list: Device[]): Device[] {
    const out: Device[] = [];
    for (let i = 0; i < list.length; i++) {
      const raw: Device = list[i];
      const d: Device = new Device(raw.id, raw.name, raw.type);
      d.power = raw.power === true;
      d.level = Number(raw.level);
      d.temperature = Number(raw.temperature);
      d.openRatio = Number(raw.openRatio);
      out.push(d);
    }
    return out;
  }

  private static reviveRules(list: Rule[]): Rule[] {
    const out: Rule[] = [];
    for (let i = 0; i < list.length; i++) {
      const raw: Rule = list[i];
      const r: Rule = new Rule(raw.id, raw.name);
      r.enabled = raw.enabled !== false;
      r.priority = Number(raw.priority);
      r.logic = raw.logic;
      r.order = Number(raw.order);
      const conds: Condition[] = [];
      for (let j = 0; j < raw.conditions.length; j++) {
        const c: Condition = raw.conditions[j];
        conds.push(new Condition(c.field, c.op, Number(c.value)));
      }
      r.conditions = conds;
      const acts: Action[] = [];
      for (let k = 0; k < raw.actions.length; k++) {
        const a: Action = raw.actions[k];
        acts.push(new Action(a.deviceId, a.attr, Number(a.value)));
      }
      r.actions = acts;
      out.push(r);
    }
    return out;
  }

  private static reviveScenarios(list: Scenario[]): Scenario[] {
    const out: Scenario[] = [];
    for (let i = 0; i < list.length; i++) {
      const raw: Scenario = list[i];
      out.push(new Scenario(raw.id, raw.name, AppStore.reviveEnv(raw.environment)));
    }
    return out;
  }

  private static reviveLogs(list: ExecutionLog[]): ExecutionLog[] {
    const out: ExecutionLog[] = [];
    for (let i = 0; i < list.length; i++) {
      const raw: ExecutionLog = list[i];
      const log: ExecutionLog = new ExecutionLog();
      log.seq = Number(raw.seq);
      log.ruleId = raw.ruleId;
      log.ruleName = raw.ruleName;
      log.priority = Number(raw.priority);
      log.conditionText = raw.conditionText;
      log.actionText = raw.actionText;
      log.changeText = raw.changeText;
      log.time = raw.time;
      out.push(log);
    }
    return out;
  }

  private toJson(): string {
    const snap: StoreSnapshot = new StoreSnapshot();
    snap.devices = this.devices;
    snap.rules = this.rules;
    snap.scenarios = this.scenarios;
    snap.environment = this.environment;
    snap.logs = this.logs;
    snap.orderSeed = this.orderSeed;
    return JSON.stringify(snap);
  }

  async save(): Promise<void> {
    if (this.pref === null) {
      return;
    }
    try {
      await this.pref.put(PREF_KEY, this.toJson());
      await this.pref.flush();
    } catch (err) {
      console.error('存档写入失败：' + JSON.stringify(err));
    }
  }

  nextOrder(): number {
    this.orderSeed = this.orderSeed + 1;
    return this.orderSeed;
  }

  findRule(ruleId: string): Rule | null {
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].id === ruleId) {
        return this.rules[i];
      }
    }
    return null;
  }

  addRule(rule: Rule): void {
    rule.order = this.nextOrder();
    this.rules.push(rule);
  }

  replaceRule(rule: Rule): void {
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].id === rule.id) {
        this.rules[i] = rule;
        return;
      }
    }
    this.addRule(rule);
  }

  deleteRule(ruleId: string): void {
    const left: Rule[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].id !== ruleId) {
        left.push(this.rules[i]);
      }
    }
    this.rules = left;
  }

  setRuleEnabled(ruleId: string, enabled: boolean): void {
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].id === ruleId) {
        this.rules[i].enabled = enabled;
        return;
      }
    }
  }

  /** 新日志插到最前面，只留最近 50 条，防止存档越滚越大 */
  pushLogs(newLogs: ExecutionLog[]): void {
    const merged: ExecutionLog[] = newLogs.concat(this.logs);
    this.logs = merged.slice(0, MAX_LOG);
  }

  clearLogs(): void {
    this.logs = [];
  }
}
