# SPEC — models-json-e2big-stdin

> T1 bug fix。外部用户 Gorlen-boot 在 issue #1 报的，已在该 issue 下公开承诺修复并回帖验证。

## Done — ONE measurable sentence
- 用一个 2 万模型（约 1.6MB）的 `/v1/models` 响应体喂进脚本的模型解析路径，不再出现 `Argument list too long`，且解析出 `TOTAL:20000`（修复前同一输入必定报错、模型数打印为空）。

## What sunke wants (plain language)  [Objective]
- 模型列表一大，脚本就报「参数列表过长」，然后打印「发现 空 个模型」。把这个修掉。
- 根因不是脚本路径长，是**把整个模型列表 JSON 当环境变量传给 python**：`execve()` 对参数/环境变量有硬上限（Linux 单个字符串 `MAX_ARG_STRLEN` = 128KB；macOS 是总量 `kern.argmax` ≈ 1MB）。超了内核直接返回 `E2BIG`，子进程压根没起来。
- 修法是改走 **stdin 管道** —— 管道没有这个上限。
- **同一个写法有三处，必须一起改**，只改报障那处等于没修：
  - `api-model-tester.sh:2777` `API_BODY="$BODY"`（issue 报的那处）→ 改 stdin 管道
  - `api-model-tester.sh:1513` `OC_MODELS="$oc_models"`（heredoc，stdin 已被占用）→ 改临时文件传路径
  - `api-model-tester.sh:1659` `OC_MODELS="$OC_MODELS"`（两个载荷，stdin 装不下）→ 改临时文件传路径

  > **契约更正（2026-08-01）**：初稿写「两处」，是我漏数了。测试里的结构守卫（grep 全脚本找 `python3` + env 传载荷）抓到了第三处 1659。已按同一根因一并修复，故重新 propose。

## Out of scope (what we will NOT do)
- 不重构脚本其它部分：不动分类逻辑、不动输出格式、不动任何 UI 文案。
- 不改其它用 env 传**小**值的 python 调用（`OC_VER`、`RESULTS_FILE`、`VERIFIED_DATE` 等，量级固定且远低于上限，改了只增大 diff 不降风险）。
- 不做版本号 bump / release，那是修完之后单独的事。

## How will I know it works (Karpathy gate — required to approve)

### Surface (which user-facing surface — pick one or more)
- [ ] web — Interceptor / agent-browser harness
- [x] cli — fresh shell + actual command
- [ ] api — curl against real endpoint
- [ ] lib — 5-line consumer script
- [ ] none — pure doc/config change (no simulate step)

### Acceptance scenarios (each = observable user action + observable outcome)
- 把 20000 模型（约 1.6MB）的 JSON 喂给模型解析路径 → 打印 `TOTAL:20000`，无 `Argument list too long`，退出码 0
- 把 1273 模型（贴近本仓 README 宣传的规模）的 JSON 喂进去 → 计数正确，无报错
- 喂一段非 JSON 垃圾 → 仍输出 `PARSE_ERROR` 且以 1 退出（错误路径没被改坏）
- 喂 `{"data":[]}` → 仍输出 `NO_MODELS` 且以 0 退出

### Regression guards (what must NOT break — list things to recheck)
- 仍是同一套 `TOTAL:` / `CHAT_COUNT:` / `CAT:` / `CHAT:` / `NONCHAT:` 前缀输出，下游那些 `grep "^TOTAL:"`、`cut -d: -f2` 不用改
- chat 与非 chat（Embedding/Rerank、Audio、Image）的分类结果与修复前逐字一致
- 1513 那处改完后，OpenClaw 状态展示（默认模型 / fallback / 版本）显示不变
- `bash -n api-model-tester.sh` 语法通过

### Targeted tests (repo-relative paths; one per bullet, or `full-suite`)
- tests/test_large_model_list.sh

## Plan
- [x] 复现：env 传大 JSON 触发 `OSError: [Errno 7] Argument list too long`
- [x] 定位两处调用点（2777、1513）
- [x] 加回归测试 `tests/test_large_model_list.sh`（先红：4 项失败）
- [x] 改 2777 → stdin 管道；parser 改 `sys.stdin.read()`
- [x] 改 1513 → 临时文件 + `OC_STATUS_FILE`/`OC_MODELS_FILE` 传路径
- [x] 改 1659 → 同上（结构守卫抓出来的第三处）
- [x] 测试转绿（6/6）+ `bash -n` 通过
- [x] 补验：1513/1659 两块用 895KB 载荷实跑，exit 0 输出正常
- [x] 回归核对：新旧 parser 输出 1807 行逐字一致（分类/计数/前缀未变）
- [ ] 等 sunke 口令 ship；ship 后回 issue #1 请报告者验证

## Dead ends (filled DURING work — approaches tried & rejected, don't retry)
- 三处统一改 stdin 管道 → 行不通：1513 是 heredoc，stdin 已被 heredoc 本身占用；1659 有两个载荷，stdin 只能装一个。故 stdin 只用在 2777，另两处走临时文件传路径。两者都满足「载荷不进 env」这一不变式，测试守的是不变式而非机制。
- 测试里用 `printf ... | grep -q` 断言 → 假失败：脚本开了 `set -o pipefail`，`grep -q` 命中即退出导致写端拿到 EPIPE，管道整体判失败，把 grep 的成功盖掉。改用 herestring `grep -q X <<< "$out"` 绕开管道。
