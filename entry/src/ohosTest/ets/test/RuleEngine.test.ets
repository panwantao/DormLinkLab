import { describe, it, expect } from '@ohos/hypium';
import { RuleEngine } from '../../../main/ets/model/RuleEngine';
import { MockData } from '../../../main/ets/model/MockData';
import {
  Action,
  AttrKey,
  Condition,
  Device,
  DeviceType,
  EnvKey,
  Environment,
  Logic,
  Rule,
  RunResult
} from '../../../main/ets/model/Types';

/** 造一条只改开关的规则，测试里反复用 */
function makeSwitchRule(id: string, name: string, priority: number, order: number, deviceId: string,
  value: number): Rule {
  const rule: Rule = new Rule(id, name);
  rule.priority = priority;
  rule.order = order;
  rule.conditions = [new Condition(EnvKey.TEMPERATURE, '>', 30)];
  rule.actions = [new Action(deviceId, AttrKey.POWER, value)];
  return rule;
}

export default function ruleEngineTest() {
  describe('RuleEngineTest', () => {

    it('normal_single_condition', 0, () => {
      const devices: Device[] = MockData.seedDevices();
      const rules: Rule[] = MockData.seedRules();
      const env: Environment = new Environment(30, 55, 300, false);
      const result: RunResult = RuleEngine.runOnce(devices, rules, env, '12-09 10:00:00');
      const ac: Device = RuleEngine.findDevice(result.devices, 'dev_ac') as Device;
      expect(result.triggeredCount).assertEqual(1);
      expect(ac.power).assertTrue();
      expect(ac.temperature).assertEqual(24);
    });

    it('boundary_equal_threshold_not_trigger', 0, () => {
      const devices: Device[] = MockData.seedDevices();
      const rules: Rule[] = MockData.seedRules();
      const envEqual: Environment = new Environment(28, 55, 300, true);
      expect(RuleEngine.isTriggered(rules[0], envEqual)).assertFalse();
      const envAbove: Environment = new Environment(28.5, 55, 300, true);
      expect(RuleEngine.isTriggered(rules[0], envAbove)).assertTrue();
    });

    it('two_conditions_and_logic', 0, () => {
      const devices: Device[] = MockData.seedDevices();
      const rules: Rule[] = MockData.seedRules();
      // 闷热换气：温度>26 且 湿度>70
      const fanRule: Rule = rules[4];
      const hit: Environment = new Environment(27, 80, 200, true);
      const halfHit: Environment = new Environment(27, 60, 200, true);
      expect(RuleEngine.isTriggered(fanRule, hit)).assertTrue();
      expect(RuleEngine.isTriggered(fanRule, halfHit)).assertFalse();
      const result: RunResult = RuleEngine.runOnce(devices, [fanRule], hit, '12-09 10:01:00');
      const fan: Device = RuleEngine.findDevice(result.devices, 'dev_fan') as Device;
      expect(fan.power).assertTrue();
      expect(fan.level).assertEqual(80);
    });

    it('conflict_higher_priority_wins', 0, () => {
      const devices: Device[] = MockData.seedDevices();
      const rules: Rule[] = MockData.seedRules();
      const env: Environment = new Environment(26, 55, 900, true);
      const result: RunResult = RuleEngine.runOnce(devices, rules, env, '12-09 10:02:00');
      const light: Device = RuleEngine.findDevice(result.devices, 'dev_light') as Device;
      expect(light.power).assertFalse();
      expect(result.conflicts.length).assertEqual(1);
      expect(result.conflicts[0].winnerRuleName).assertEqual('强光护眼关灯');
      expect(result.conflicts[0].loserRuleName).assertEqual('回宿舍开灯');
    });

    it('conflict_same_priority_keep_order', 0, () => {
      const devices: Device[] = MockData.seedDevices();
      const first: Rule = makeSwitchRule('r_a', '先建的规则', 5, 1, 'dev_light', 1);
      const second: Rule = makeSwitchRule('r_b', '后建的规则', 5, 2, 'dev_light', 0);
      const env: Environment = new Environment(31, 55, 300, true);
      const result: RunResult = RuleEngine.runOnce(devices, [second, first], env, '12-09 10:03:00');
      const light: Device = RuleEngine.findDevice(result.devices, 'dev_light') as Device;
      expect(light.power).assertTrue();
      expect(result.conflicts.length).assertEqual(1);
      expect(result.conflicts[0].winnerRuleName).assertEqual('先建的规则');
    });

    it('disabled_rule_skip', 0, () => {
      const devices: Device[] = MockData.seedDevices();
      const rule: Rule = MockData.seedRules()[0];
      rule.enabled = false;
      const env: Environment = new Environment(32, 55, 300, true);
      const result: RunResult = RuleEngine.runOnce(devices, [rule], env, '12-09 10:04:00');
      const ac: Device = RuleEngine.findDevice(result.devices, 'dev_ac') as Device;
      expect(result.triggeredCount).assertEqual(0);
      expect(ac.power).assertFalse();
    });

    it('abnormal_empty_condition_and_missing_device', 0, () => {
      const devices: Device[] = MockData.seedDevices();
      const emptyRule: Rule = new Rule('r_empty', '没有条件的规则');
      emptyRule.conditions = [];
      emptyRule.actions = [new Action('dev_ac', AttrKey.POWER, 1)];

      const ghostRule: Rule = new Rule('r_ghost', '指向不存在设备的规则');
      ghostRule.conditions = [new Condition(EnvKey.TEMPERATURE, '>', 10)];
      ghostRule.actions = [new Action('dev_not_exist', AttrKey.POWER, 1)];

      const env: Environment = new Environment(32, 55, 300, true);
      const result: RunResult = RuleEngine.runOnce(devices, [emptyRule, ghostRule], env, '12-09 10:05:00');
      const ac: Device = RuleEngine.findDevice(result.devices, 'dev_ac') as Device;
      expect(result.triggeredCount).assertEqual(1);
      expect(result.changedCount).assertEqual(0);
      expect(ac.power).assertFalse();
      expect(result.logs[0].actionText).assertContain('跳过');
    });

    it('abnormal_value_clamped', 0, () => {
      const devices: Device[] = MockData.seedDevices();
      const rule: Rule = new Rule('r_overflow', '越界设置');
      rule.priority = 1;
      rule.order = 1;
      rule.conditions = [new Condition(EnvKey.TEMPERATURE, '>', 10)];
      rule.actions = [new Action('dev_light', AttrKey.LEVEL, 150), new Action('dev_ac', AttrKey.TEMPERATURE, 40)];
      const env: Environment = new Environment(20, 55, 300, true);
      const result: RunResult = RuleEngine.runOnce(devices, [rule], env, '12-09 10:06:00');
      const light: Device = RuleEngine.findDevice(result.devices, 'dev_light') as Device;
      const ac: Device = RuleEngine.findDevice(result.devices, 'dev_ac') as Device;
      expect(light.level).assertEqual(100);
      expect(ac.temperature).assertEqual(30);
    });

    it('log_order_follow_priority', 0, () => {
      const devices: Device[] = MockData.seedDevices();
      const rules: Rule[] = MockData.seedRules();
      const env: Environment = new Environment(30, 88, 40, true);
      const result: RunResult = RuleEngine.runOnce(devices, rules, env, '12-09 10:07:00');
      expect(result.logs.length).assertEqual(result.triggeredCount);
      expect(result.logs[0].priority).assertEqual(8);
      expect(result.logs[1].priority).assertEqual(7);
      expect(result.logs[0].seq).assertEqual(1);
    });

    it('validate_rule_rejects_empty_name', 0, () => {
      const devices: Device[] = MockData.seedDevices();
      const rule: Rule = new Rule('r_bad', '   ');
      rule.conditions = [new Condition(EnvKey.TEMPERATURE, '>', 28)];
      rule.actions = [new Action('dev_ac', AttrKey.POWER, 1)];
      const errors: string[] = RuleEngine.validateRule(rule, devices);
      expect(errors.length > 0).assertTrue();
    });
  });
}
