# 宿联工坊 DormLink Lab

《鸿蒙高级应用开发工程师认证》期末大作业 · 主题三「联动实验室」——智能宿舍自动化规则编排 App。

作者：潘万涛（20230313213，23物联2班）
开发环境：DevEco Studio 5.0.3 Release，HarmonyOS SDK 5.0.0(API 12)，Stage 模型，ArkTS / ArkUI

---

## 一、这个 App 干什么

宿舍里空调、加湿器、灯、窗帘、排风扇各管各的，没人愿意每天手动调。
「宿联工坊」把这件事变成“编规则”：你先在模拟环境里改温度、湿度、光照、有没有人，
再让规则引擎按条件自动去开关设备，最后看日志确认到底哪条规则动了哪台设备。

核心不是界面好看，而是**规则真的被算出来了**：条件怎么匹配、优先级怎么排、两台规则抢同一个设备时谁生效，
都能在执行日志里一条一条对上。

## 二、功能清单

| 功能 | 说明 |
| --- | --- |
| 模拟环境 | 温度 16–38℃、湿度 10–95%、光照 0–1200lx、宿舍有人/无人，四项都能调 |
| 5 类设备 | 空调（开关 + 设定温度）、加湿器（开关 + 档位）、主灯（开关 + 亮度）、窗帘（开合度）、排风扇（开关 + 风速） |
| 规则编排 | 新建 / 编辑 / 启停 / 删除规则，条件支持 6 种比较符、AND / OR 组合，动作可挂多台设备 |
| 优先级与冲突 | 优先级 0–99，数字大先执行；同优先级按创建顺序；同一设备同一属性被抢时后到者作废并写入冲突记录 |
| 执行日志 | 每条触发规则记录序号、优先级、环境实际值、动作前后值，最近 50 条 |
| 环境场景 | 内置「盛夏午后」「梅雨深夜」「宿舍无人」三组场景，可一键切换，也能把当前环境存成自定义场景 |
| 持久化 | 设备状态、规则、场景、日志全部存 Preferences，杀进程重进仍然在 |
| 单元测试 | 10 条 Hypium 用例，覆盖正常、边界、异常，全部针对规则引擎纯函数 |

## 三、目录结构

```
DormLinkLab/
├── AppScope/                         # 应用级配置与图标
├── entry/src/main/ets/
│   ├── entryability/EntryAbility.ets # 入口 Ability
│   ├── model/
│   │   ├── Types.ets                 # 数据模型（Device / Environment / Rule / Condition / Action ...）
│   │   ├── RuleEngine.ets            # 规则引擎：条件匹配、优先级排序、冲突仲裁、日志生成
│   │   ├── AppStore.ets              # 单例仓库 + Preferences 读写
│   │   └── MockData.ets              # 首次启动的演示数据
│   └── pages/
│       ├── Index.ets                 # 控制台 / 规则 / 日志 三个 Tab
│       └── RuleEditPage.ets          # 规则新建与编辑
├── entry/src/ohosTest/ets/test/      # RuleEngine 单元测试
└── docs/软件需求说明书.md
```

## 四、怎么跑起来

1. DevEco Studio → Open → 选到 `DormLinkLab` 目录（不是 entry），等待 Sync 完成。
2. 首次打开如果提示 SDK 版本不一致，在 `File → Project Structure → Project` 里把
   `compileSdkVersion / compatibleSdkVersion` 调到本机的 API 12（5.0.0）。
3. 用 Previewer 预览 `Index.ets`，或点 `Run` 跑到模拟器 / 真机；真机需要先登录华为账号自动签名。
4. 进控制台 → 点「盛夏午后」→ 点「执行联动」，能看到空调 24℃、主灯关闭、冲突提示；
   再切「梅雨深夜」执行一次，排风扇和加湿器会动。

## 五、怎么跑测试

在 DevEco Studio 里右键 `entry/src/ohosTest/ets/test/RuleEngine.test.ets` → `Run`，
或命令行：

```
hvigorw --mode module -p module=entry@ohosTest -p product=default test
```

10 条用例全绿即可。测试只依赖 `RuleEngine` 与 `MockData`，不需要设备、不需要 UI。

## 六、截图

见 `docs/screenshots/`（控制台、规则列表、规则编辑、日志、执行结果、持久化恢复、测试结果）。

## 七、已知不足

- 环境是纯 Mock，没有接真实温湿度传感器，也不会自动随时间变化。
- 规则只在点「执行联动」时算一次，没有做常驻后台监听。
- 冲突处理是“先到先得”，没有做多轮收敛，复杂规则组合下可能需要手动调优先级。
