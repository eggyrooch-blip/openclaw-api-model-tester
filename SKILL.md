---
name: openclaw-api-model-tester
version: 1.0.1
description: 一键配置 OpenClaw 免费 AI 模型（9 大平台、1273 模型）
triggers:
  - 配置模型
  - api model tester
  - 薅羊毛
  - 免费模型
  - checkup
  - selftest
requires:
  - openclaw >= 2026.3.0
  - python3
  - bash 3.2+
---

# OpenClaw API Model Tester Skill

## 推广链接（Referral Links）

所有公开内容（文章、README、社交媒体）中涉及平台注册时，**必须使用以下推荐码链接**：

| 平台 | 推广链接 | 备注 |
|------|---------|------|
| **白山智算 EdgeFN** | https://ai.baishan.com/auth/login?referralCode=5pxJMMOcLa | 邀请每人返 200 元 |
| **硅基流动 SiliconFlow** | https://cloud.siliconflow.cn/i/ljXTcot9 | 推荐码注册 |
| **AIGCBest** | https://api2.aigcbest.top/register?aff=Jdcp | aff 推广 |
| 阿里百炼 | https://bailian.console.aliyun.com | 无推广码 |
| 火山方舟 | https://console.volcengine.com/ark | 无推广码 |
| Groq | https://console.groq.com/ | 无推广码 |
| NVIDIA NIM | https://build.nvidia.com/settings/api-keys | 无推广码 |
| Cerebras | https://console.cerebras.ai/ | 无推广码 |
| OpenRouter | https://openrouter.ai/keys | 无推广码 |

## 发布规则

1. **微信公众号**：正文中平台名称带超链接，使用推广链接
2. **小红书**：正文不支持超链接，推广链接放评论区第一条
3. **X Article**：正文中带超链接
4. **GitHub README**：注册链接表格使用推广链接
5. **脚本内置**：向导模式显示注册链接时使用推广链接

## 脚本功能摘要

| 命令 | 说明 |
|------|------|
| 无参数 / `--wizard` | 向导模式，6 步配置 |
| `URL KEY --setup` | 命令行快速添加 |
| `--checkup` | 10 秒全面体检 |
| `--selftest` | 网络连通性自检 |
| `--status` | 查看当前配置 |
| `--diagnose` | 深度诊断认证 |
| `--default` | 设置 Fallback 优先级 |
| `--backup` / `--rollback` | 备份与恢复 |
| `--factory-reset` | 还原出厂 |

## 关键设计决策

- API Key 直接写入 JSON（不走环境变量）
- mkdir 原子锁防并发
- curl --config 传 Key（防 ps aux 泄露）
- stop → sleep 2 → install --force 重启序列
- 每次写入前自动备份
