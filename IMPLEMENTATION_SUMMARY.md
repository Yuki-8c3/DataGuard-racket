# DatumGuard-racket 实现说明

## 1. 项目目标

DatumGuard-racket 是一个基于 Racket 实现的配置库 / 配置解析框架原型，目标是把程序启动时的大量业务参数，转变为可解析、可校验、可合并、可追踪的配置文件驱动流程。

它的设计目标包括：

- 使用少量特殊 CLI 参数控制运行模式
- 将大部分业务行为通过配置文件定义
- 支持配置的递归展开与层级组合
- 支持配置约束校验与诊断输出
- 支持 debug、validate、dry-run、mock 等运行模式语义

---

## 2. 当前已实现内容

### 2.1 CLI 入口

项目已经实现了基本的命令行参数支持，包括：

- `--config`
- `--debug`
- `--dry-run`
- `--mock`
- `--validate`
- `--help`
- `--config-help`

入口文件是：

- [main.rkt](main.rkt)

### 2.2 配置读取与安全边界

当前实现已经包含：

- 配置文件路径解析
- 基本的路径合法性检查
- datum stream 读取
- 基于文件大小、datum 数量、datum 嵌套深度、字符串长度等的基础资源限制

相关模块：

- [config/path-policy.rkt](config/path-policy.rkt)
- [config/reader.rkt](config/reader.rkt)

### 2.3 配置解析

当前已经支持：

- 读取 Racket datum 形式的配置内容
- 将其解析为简单 AST 结构
- 识别普通配置项、section、directive 等结构

相关模块：

- [config/parser.rkt](config/parser.rkt)

### 2.4 配置展开与引用链

当前已经具备递归展开的骨架，支持：

- `extends`
- `include`
- `reference`

实现中已经把展开过程与引用链信息记录下来，便于后续扩展为完整的继承链和引用链展示。

相关模块：

- [config/resolver.rkt](config/resolver.rkt)

### 2.5 配置合并与覆盖策略

当前已经开始实现配置层级合并，具备：

- 配置层的顺序化合并
- 覆盖行为的基础结构
- 覆盖链 / 来源记录的雏形

相关模块：

- [config/merger.rkt](config/merger.rkt)

### 2.6 约束校验

当前已经实现了一个基础 schema 校验框架，能够检查：

- 字段是否存在
- 字段类型
- 枚举值
- 数值范围

相关模块：

- [config/validator.rkt](config/validator.rkt)
- [config/schema.rkt](config/schema.rkt)

### 2.7 warning / diagnostic

项目已经为错误和 warning 提供统一诊断结构，包含：

- severity
- phase
- code
- message
- path
- actual
- expected

相关模块：

- [config/diagnostics.rkt](config/diagnostics.rkt)

### 2.8 执行计划与运行模式

当前已实现运行模式的入口结构，并为 validate / dry-run / mock / normal run 提供了执行计划输出骨架：

- [config/planner.rkt](config/planner.rkt)
- [config/runtime.rkt](config/runtime.rkt)

### 2.9 测试与示例

项目中已经加入了：

- 基础测试用例
- 示例配置文件
- 示例输出文件

相关内容：

- [tests/config-test.rkt](tests/config-test.rkt)
- [examples/sample-config.rktd](examples/sample-config.rktd)
- [examples/base.rktd](examples/base.rktd)
- [examples/city-scene.rktd](examples/city-scene.rktd)
- [examples/standard/resource/gpu-1.rktd](examples/standard/resource/gpu-1.rktd)
- [examples/sample-output.txt](examples/sample-output.txt)

---

## 3. 当前模块划分

项目结构如下：

- [main.rkt](main.rkt)
  - 主入口

- [config/cli.rkt](config/cli.rkt)
  - 命令行参数解析

- [config/path-policy.rkt](config/path-policy.rkt)
  - 配置文件路径安全解析

- [config/reader.rkt](config/reader.rkt)
  - datum stream 读取与基础限制

- [config/parser.rkt](config/parser.rkt)
  - 配置 AST 解析

- [config/resolver.rkt](config/resolver.rkt)
  - 递归展开与引用链处理

- [config/merger.rkt](config/merger.rkt)
  - 合并与覆盖策略

- [config/validator.rkt](config/validator.rkt)
  - 基础 schema 校验

- [config/schema.rkt](config/schema.rkt)
  - 约束规则定义

- [config/analyzer.rkt](config/analyzer.rkt)
  - warning 分析

- [config/planner.rkt](config/planner.rkt)
  - 执行计划生成

- [config/runtime.rkt](config/runtime.rkt)
  - runtime 模式分发

- [config/diagnostics.rkt](config/diagnostics.rkt)
  - 统一诊断结构

---

## 4. 处理流程

当前实现已经形成了一个基础流程：

1. 输入阶段
   - 解析 CLI 参数

2. 文件访问阶段
   - 检查配置文件路径

3. datum stream 读取阶段
   - 读取配置内容
   - 做基础大小和结构限制

4. 语法解析阶段
   - 解析为 AST

5. 展开阶段
   - 递归处理引用与依赖文件

6. 合并阶段
   - 合并多个配置层

7. 校验阶段
   - 检查字段类型、枚举、范围等

8. warning / diagnostics 阶段
   - 输出诊断信息

9. 运行决策阶段
   - 进入 validate / dry-run / mock / normal run 的入口

---

## 5. 配置覆盖策略说明

当前版本已经具备一个基础的“层次合并”思路，其设计意图是：

- 标准配置作为基础层
- 父配置 / include 配置作为中间层
- 用户配置作为当前层
- CLI 参数作为运行时覆盖层

合并时采用“后者覆盖前者”的基本规则，后续可扩展为：

- 深度合并
- 字段级覆盖
- 对象级覆盖
- 覆盖链追踪

---

## 6. 安全边界说明

当前实现已经把配置文件视为不可信输入，因此做了以下基本约束：

- 不执行配置文件内容
- 只按 datum 数据读取
- 限制文件大小
- 限制 datum 数量
- 限制递归嵌套深度
- 限制字符串和集合长度

后续可以继续加强：

- 最大加载文件数量
- 最大总读取字节数
- 最大递归深度
- 限制引用路径范围
- 区分信任边界

---

## 7. 运行方式

### validate

仅检查配置是否合法，不执行真实任务。

### dry-run

构建执行计划，展示将要执行的动作，但不产生真实副作用。

### mock

使用模拟依赖执行测试流程。

### normal run

真实执行任务。

---

## 8. 示例配置

示例配置文件如下：

```racket
(extends "base.rktd")
(include "city-scene.rktd")
(reference "standard/resource/gpu-1.rktd")

(model
  (version "v1.2")
  (runtime torch))

(simulation
  (scenario-set city)
  (timeout 3600)
  (retry 3))
```

---

## 9. 示例输出

示例输出文件位于：

- [examples/sample-output.txt](examples/sample-output.txt)

它展示了当前版本的配置报告输出格式，包括：

- 配置文件路径
- 运行模式
- diagnostics 信息
- 合并后的最终配置内容

---

## 10. 当前状态与后续扩展建议

当前版本已经具备一个可演示的配置框架雏形，主要特点是：

- 结构清晰
- 模块职责明确
- 运行流程完整
- 可继续扩展为真正的生产级配置系统

后续可以继续增强的方向包括：

1. 完整的字段级覆盖链
2. 更复杂的继承与引用关系处理
3. 依赖关系与互斥条件校验
4. 版本兼容性规则
5. 更完整的 mock / dry-run / normal run 行为
6. 外部 schema 注册机制
7. 更严格的安全策略与资源限额

---

## 11. 运行说明

如果安装了 Racket，可以运行：

```bash
racket main.rkt --config examples/sample-config.rktd --validate --debug
```

也可以运行测试：

```bash
racket tests/config-test.rkt
```
