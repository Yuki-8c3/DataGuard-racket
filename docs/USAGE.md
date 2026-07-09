# DatumGuard 外部调用指南

DatumGuard 是一个基于 Racket datum stream 的配置读取、展开、合并、校验和运行决策框架。配置文件被视为不可信数据：库只读取 datum，不执行 `eval`。

## 1. 命令行调用

最简单的方式是直接运行入口文件：

```powershell
racket main.rkt --config examples\sample-config.rktd --validate
```

常用模式：

```powershell
racket main.rkt --config examples\sample-config.rktd --validate --debug
racket main.rkt --config examples\sample-config.rktd --dry-run
racket main.rkt --config examples\sample-config.rktd --mock
```

模式含义：

- `--validate`：只读取、展开、合并、校验配置，不执行任务。
- `--dry-run`：生成执行计划，使用 plan-only dependencies，不产生真实副作用。
- `--mock`：使用 fake dependencies 跑模拟流程，不访问真实外部系统。
- `--debug`：额外输出展开层、引用链和 merge trace。

## 2. 在 Racket 代码中调用

外部项目可以直接 require 这些模块：

```racket
#lang racket

(require "path/to/DatumGuard-racket/config/resolver.rkt"
         "path/to/DatumGuard-racket/config/merger.rkt"
         "path/to/DatumGuard-racket/config/validator.rkt"
         "path/to/DatumGuard-racket/config/analyzer.rkt"
         "path/to/DatumGuard-racket/config/runtime.rkt"
         "path/to/DatumGuard-racket/config/schema.rkt"
         "path/to/DatumGuard-racket/config/diagnostics.rkt")
```

完整 pipeline 示例：

```racket
#lang racket

(require "config/resolver.rkt"
         "config/merger.rkt"
         "config/validator.rkt"
         "config/analyzer.rkt"
         "config/runtime.rkt"
         "config/schema.rkt"
         "config/diagnostics.rkt")

(define config-path (string->path "examples/sample-config.rktd"))
(define root (current-directory))

(define-values (layers expand-diags)
  (expand-config/report config-path #:root root))

(define-values (merged merge-traces merge-diags)
  (merge-layers/checked layers default-schema))

(define validation-diags (validate-config merged default-schema))
(define warning-diags (analyze-config merged))

(define all-diags
  (append expand-diags merge-diags validation-diags warning-diags))

(for ([diag (in-list all-diags)])
  (displayln (diagnostic->string diag)))

(define result (decide-run merged 'dry-run all-diags))
(displayln result)
```

## 3. 关键模块和接口

### `config/resolver.rkt`

负责递归展开配置文件。

主要接口：

```racket
(expand-config/report path #:root root #:limits limits)
```

返回：

```racket
(values layers diagnostics)
```

其中 `layers` 是 `config-layer` 列表。每个 layer 包含：

- `path`：配置来源文件。
- `entries`：该文件解析出的配置 hash。
- `chain`：引用链。
- `kind`：来源类型，可能是 `reference`、`extends`、`include`、`current`。

展开限制：

```racket
(expand-limits max-depth max-files max-total-bytes max-layers)
```

### `config/merger.rkt`

负责按来源语义合并配置。

默认优先级：

```text
reference < extends < include < current
```

主要接口：

```racket
(merge-layers layers)
(merge-layers/report layers)
(merge-layers/checked layers schema)
```

推荐外部项目使用：

```racket
(merge-layers/checked layers schema)
```

它返回：

```racket
(values merged traces diagnostics)
```

- `merged`：最终配置 hash。
- `traces`：字段设置和覆盖链。
- `diagnostics`：合并阶段错误，例如 `merge-forbidden`。

### `config/schema.rkt`

负责加载 schema。

主要接口：

```racket
(load-schema path)
(load-schema/report path)
default-schema
```

schema 文件示例：

```racket
(schema
  (field model.version
    (required #t)
    (type string))

  (field simulation.timeout
    (required #t)
    (type integer)
    (min 1)
    (max 86400)
    (merge replace)))
```

当前支持的规则：

- `required`
- `type`
- `enum`
- `min`
- `max`
- `deprecated`
- `merge`

当前支持的 merge policy：

- `replace`：后层覆盖前层，默认策略。
- `forbid`：字段一旦被设置，不允许后续不同值覆盖。

### `config/validator.rkt`

负责 schema 校验。

```racket
(validate-config merged schema)
```

会检查：

- 必填字段
- 类型
- 枚举
- 范围
- unknown field

### `config/analyzer.rkt`

负责 warning 分析。

```racket
(analyze-config merged)
```

warning 不阻止 validate，但应提示用户风险。

### `config/runtime.rkt`

负责运行模式决策。

```racket
(decide-run merged mode diagnostics)
```

返回 `execution-result`，包含：

- `mode`
- `status`
- `plan`
- `dependencies`
- `side-effects?`
- `message`

## 4. 诊断处理

所有阶段都返回 diagnostics。外部调用方应统一收集：

```racket
(define all-diags
  (append expand-diags merge-diags validation-diags warning-diags))
```

打印给人看：

```racket
(for ([diag (in-list all-diags)])
  (displayln (diagnostic->string diag)))
```

判断是否有 error：

```racket
(for/or ([diag (in-list all-diags)])
  (eq? (diagnostic-severity diag) 'error))
```

## 5. 推荐外部集成方式

外部程序一般按这个顺序调用：

```text
1. resolve config path
2. expand-config/report
3. load-schema 或使用 default-schema
4. merge-layers/checked
5. validate-config
6. analyze-config
7. decide-run
8. 根据 execution-result 执行业务逻辑
```

如果你只是做校验工具，停在第 6 步即可。

如果你做 dry-run 工具，调用第 7 步时传入 `'dry-run`。

如果你做 mock 测试，调用第 7 步时传入 `'mock`。

## 6. 测试

运行测试：

```powershell
raco test tests\config-test.rkt
```

当前测试覆盖：

- CLI 参数错误
- datum reader 资源限制
- parser 错误恢复
- resolver 递归展开、安全边界和资源限制
- merge priority 和 override trace
- merge policy
- schema loader
- validator
- warning analyzer
- runtime mode
- `main.rkt` 端到端输出