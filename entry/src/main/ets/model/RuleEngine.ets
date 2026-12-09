import {
  Action,
  AttrKey,
  Condition,
  ConflictRecord,
  Device,
  DeviceChange,
  DeviceType,
  EnvKey,
  Environment,
  ExecutionLog,
  Logic,
  Rule,
  RunResult
} from './Types';

/**
 * 规则引擎。
 * 全部做成静态方法、不碰 UI 和 Preferences，所以可以在单元测试里直接调用。
 * 主入口是 runOnce()：吃进当前设备快照、规则表、环境快照，吐出一份新的设备快照 + 日志 + 冲突表。
 */
export class RuleEngine {

  /** 读环境里的某个数值，非法字段返回 NaN，交给 matchCondition 判为不匹配 */
  static readEnv(env: Environment, field: string): number {
    if (field === EnvKey.TEMPERATURE) {
      return env.temperature;
    } else if (field === EnvKey.HUMIDITY) {
      return env.humidity;
    } else if (field === EnvKey.LIGHT) {
      return env.light;
    } else if (field === EnvKey.PRESENCE) {
      return env.presence ? 1 : 0;
    }
    return NaN;
  }

  /** NaN 自己不等于自己，用这个判断挡住空值/非法输入 */
  static isBadNumber(value: number): boolean {
    return value !== value;
  }

  /** 判断单个条件是否成立 */
  static matchCondition(cond: Condition, env: Environment): boolean {
    const left: number = RuleEngine.readEnv(env, cond.field);
    if (RuleEngine.isBadNumber(left) || RuleEngine.isBadNumber(cond.value)) {
      return false;
    }
    if (cond.op === '>') {
      return left > cond.value;
    } else if (cond.op === '>=') {
      return left >= cond.value;
    } else if (cond.op === '<') {
      return left < cond.value;
    } else if (cond.op === '<=') {
      return left <= cond.value;
    } else if (cond.op === '==') {
      return left === cond.value;
    } else if (cond.op === '!=') {
      return left !== cond.value;
    }
    return false;
  }

  /**
   * 判断整条规则是否触发。
   * 关闭的规则、没有条件的规则一律不触发，避免空规则把所有设备乱改一遍。
   */
  static isTriggered(rule: Rule, env: Environment): boolean {
    if (!rule.enabled) {
      return false;
    }
    if (rule.conditions === undefined || rule.conditions.length === 0) {
      return false;
    }
    let hitCount: number = 0;
    for (let i = 0; i < rule.conditions.length; i++) {
      if (RuleEngine.matchCondition(rule.conditions[i], env)) {
        hitCount++;
      }
    }
    if (rule.logic === Logic.OR) {
      return hitCount > 0;
    }
    return hitCount === rule.conditions.length;
  }

  /** 排序：优先级大的在前；优先级一样就按创建序号小的在前 */
  static sortByPriority(rules: Rule[]): Rule[] {
    const copy: Rule[] = rules.slice(0);
    copy.sort((a: Rule, b: Rule): number => {
      if (a.priority !== b.priority) {
        return b.priority - a.priority;
      }
      return a.order - b.order;
    });
    return copy;
  }

  static findDevice(devices: Device[], deviceId: string): Device | null {
    for (let i = 0; i < devices.length; i++) {
      if (devices[i].id === deviceId) {
        return devices[i];
      }
    }
    return null;
  }

  static clamp(value: number, min: number, max: number): number {
    if (value < min) {
      return min;
    }
    if (value > max) {
      return max;
    }
    return value;
  }

  /**
   * 把动作写到设备上。返回 false 表示这个属性不被该设备支持。
   * 越界的数值在这里被夹到合法区间，不让规则把设备设成 500% 亮度这种东西。
   */
  static applyAttr(device: Device, attr: string, value: number): boolean {
    if (attr === AttrKey.POWER) {
      device.power = value > 0;
      return true;
    } else if (attr === AttrKey.LEVEL) {
      device.level = RuleEngine.clamp(Math.round(value), 0, 100);
      return true;
    } else if (attr === AttrKey.TEMPERATURE) {
      if (device.type !== DeviceType.AC) {
        return false;
      }
      device.temperature = RuleEngine.clamp(Math.round(value), 16, 30);
      return true;
    } else if (attr === AttrKey.OPEN_RATIO) {
      if (device.type !== DeviceType.CURTAIN) {
        return false;
      }
      device.openRatio = RuleEngine.clamp(Math.round(value), 0, 100);
      return true;
    }
    return false;
  }

  static attrLabel(attr: string): string {
    if (attr === AttrKey.POWER) {
      return '开关';
    } else if (attr === AttrKey.LEVEL) {
      return '档位';
    } else if (attr === AttrKey.TEMPERATURE) {
      return '温度';
    } else if (attr === AttrKey.OPEN_RATIO) {
      return '开合度';
    }
    return attr;
  }

  /** 把设备当前值转成能读懂的文字，日志里用 */
  static describeValue(device: Device, attr: string): string {
    if (attr === AttrKey.POWER) {
      return device.power ? '开' : '关';
    } else if (attr === AttrKey.LEVEL) {
      return device.level.toString() + '%';
    } else if (attr === AttrKey.TEMPERATURE) {
      return device.temperature.toString() + '℃';
    } else if (attr === AttrKey.OPEN_RATIO) {
      return device.openRatio.toString() + '%';
    }
    return '-';
  }

  static envLabel(field: string): string {
    if (field === EnvKey.TEMPERATURE) {
      return '温度';
    } else if (field === EnvKey.HUMIDITY) {
      return '湿度';
    } else if (field === EnvKey.LIGHT) {
      return '光照';
    } else if (field === EnvKey.PRESENCE) {
      return '有人';
    }
    return field;
  }

  static envUnit(field: string): string {
    if (field === EnvKey.TEMPERATURE) {
      return '℃';
    } else if (field === EnvKey.HUMIDITY) {
      return '%';
    } else if (field === EnvKey.LIGHT) {
      return 'lx';
    }
    return '';
  }

  /** 条件的文字描述，带上环境实际值，方便对着日志排查 */
  static conditionText(rule: Rule, env: Environment): string {
    const parts: string[] = [];
    const joiner: string = rule.logic === Logic.OR ? ' 或 ' : ' 且 ';
    for (let i = 0; i < rule.conditions.length; i++) {
      const cond: Condition = rule.conditions[i];
      const unit: string = RuleEngine.envUnit(cond.field);
      let actualText: string = '';
      if (cond.field === EnvKey.PRESENCE) {
        actualText = env.presence ? '有人' : '无人';
        parts.push('当前' + actualText + ' ' + cond.op + ' ' + (cond.value > 0 ? '有人' : '无人'));
      } else {
        const actual: number = RuleEngine.readEnv(env, cond.field);
        actualText = actual.toString();
        parts.push(RuleEngine.envLabel(cond.field) + ' ' + actualText + unit + ' ' + cond.op + ' ' +
          cond.value.toString() + unit);
      }
    }
    return parts.join(joiner);
  }

  /** 规则合法性校验，保存规则前调用；返回空数组代表没问题 */
  static validateRule(rule: Rule, devices: Device[]): string[] {
    const errors: string[] = [];
    if (rule.name.trim().length === 0) {
      errors.push('规则名称不能为空');
    }
    if (rule.conditions.length === 0) {
      errors.push('至少要有一个触发条件');
    }
    if (rule.actions.length === 0) {
      errors.push('至少要有一个设备动作');
    }
    if (rule.priority < 0 || rule.priority > 99) {
      errors.push('优先级要在 0 到 99 之间');
    }
    for (let i = 0; i < rule.conditions.length; i++) {
      const cond: Condition = rule.conditions[i];
      const value: number = RuleEngine.readEnv(new Environment(0, 0, 0, false), cond.field);
      if (RuleEngine.isBadNumber(value)) {
        errors.push('第' + (i + 1) + '个条件的字段无法识别');
      }
      if (RuleEngine.isBadNumber(cond.value)) {
        errors.push('第' + (i + 1) + '个条件的阈值不是数字');
      }
      if (cond.op !== '>' && cond.op !== '>=' && cond.op !== '<' && cond.op !== '<=' &&
        cond.op !== '==' && cond.op !== '!=') {
        errors.push('第' + (i + 1) + '个条件的比较符不支持');
      }
    }
    for (let j = 0; j < rule.actions.length; j++) {
      const act: Action = rule.actions[j];
      if (RuleEngine.findDevice(devices, act.deviceId) === null) {
        errors.push('第' + (j + 1) + '个动作指向的设备不存在');
      }
      if (RuleEngine.isBadNumber(act.value)) {
        errors.push('第' + (j + 1) + '个动作的数值不是数字');
      }
    }
    return errors;
  }

  /**
   * 执行一轮联动。
   * 顺序：筛选触发规则 → 按优先级排序 → 逐条落地动作 → 同属性先到先得，后到的记冲突。
   */
  static runOnce(devices: Device[], rules: Rule[], env: Environment, time: string): RunResult {
    const result: RunResult = new RunResult();

    const work: Device[] = [];
    for (let i = 0; i < devices.length; i++) {
      work.push(devices[i].copy());
    }

    const triggered: Rule[] = [];
    for (let i = 0; i < rules.length; i++) {
      if (RuleEngine.isTriggered(rules[i], env)) {
        triggered.push(rules[i]);
      }
    }
    result.triggeredCount = triggered.length;

    const ordered: Rule[] = RuleEngine.sortByPriority(triggered);
    const taken: Map<string, Rule> = new Map<string, Rule>();
    let seq: number = 0;

    for (let i = 0; i < ordered.length; i++) {
      const rule: Rule = ordered[i];
      seq++;
      const log: ExecutionLog = new ExecutionLog();
      log.seq = seq;
      log.ruleId = rule.id;
      log.ruleName = rule.name;
      log.priority = rule.priority;
      log.conditionText = RuleEngine.conditionText(rule, env);
      log.time = time;

      const texts: string[] = [];
      for (let j = 0; j < rule.actions.length; j++) {
        const act: Action = rule.actions[j];
        const device: Device | null = RuleEngine.findDevice(work, act.deviceId);
        if (device === null) {
          texts.push('目标设备已不存在，动作跳过');
          continue;
        }
        const key: string = act.deviceId + '|' + act.attr;
        if (taken.has(key)) {
          const holder: Rule = taken.get(key) as Rule;
          const conflict: ConflictRecord = new ConflictRecord();
          conflict.deviceId = device.id;
          conflict.deviceName = device.name;
          conflict.attr = act.attr;
          conflict.winnerRuleId = holder.id;
          conflict.winnerRuleName = holder.name;
          conflict.loserRuleId = rule.id;
          conflict.loserRuleName = rule.name;
          result.conflicts.push(conflict);
          texts.push(device.name + '的' + RuleEngine.attrLabel(act.attr) + '已由《' + holder.name +
            '》控制，本条作废');
          continue;
        }
        const before: string = RuleEngine.describeValue(device, act.attr);
        const ok: boolean = RuleEngine.applyAttr(device, act.attr, act.value);
        if (!ok) {
          texts.push(device.name + '不支持' + RuleEngine.attrLabel(act.attr) + '这个属性，动作跳过');
          continue;
        }
        taken.set(key, rule);
        const after: string = RuleEngine.describeValue(device, act.attr);
        if (before !== after) {
          result.changedCount++;
        }
        const change: DeviceChange = new DeviceChange();
        change.deviceId = device.id;
        change.deviceName = device.name;
        change.attr = act.attr;
        change.before = before;
        change.after = after;
        texts.push(device.name + ' ' + before + '→' + after);
      }
      log.actionText = texts.join('；');
      result.logs.push(log);
    }

    result.devices = work;
    return result;
  }
}
