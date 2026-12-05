# API 用量同行副标题 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将 API 用量页的状态副标题移动到主标题后方，并交付 1.19.2 通用架构 DMG。

**Architecture:** 仅调整 `MenuContentView.header` 的 SwiftUI 布局，不改变状态文案来源或业务数据流。标题与副标题共享首行文字基线，订阅页套餐徽标和右侧更新时间保持现状。

**Tech Stack:** Swift 5.9、SwiftUI、macOS 14+、现有 shell 构建与 DMG 工具。

## Global Constraints

- 仅修改标题布局与发布版本，不增加功能或重构。
- `CFBundleShortVersionString` 固定为 `1.19.2`，`CFBundleVersion` 从 `84` 增至 `85`。
- 发布二进制必须同时包含 `x86_64` 与 `arm64`，最低系统版本保持 macOS 14.0。
- 不安装、替换、启动或退出 `/Applications/OpenAI 仪表盘.app`。

---

### Task 1: 调整标题布局并升版

**Files:**
- Modify: `Sources/OpenAIBar/Views.swift:570-594`
- Modify: `Resources/Info.plist:21-25`

**Interfaces:**
- Consumes: `page.rawValue`、`subtitle`、现有 `TextTone.secondary(_:)`。
- Produces: API 页同行显示的主标题与二级小标题；其他页面布局保持不变。

- [x] **Step 1: 记录当前视觉失败状态**

使用现有演示/截图入口渲染 API 页，确认 `Admin API · 组织级数据` 位于主标题下方。

- [x] **Step 2: 写入最小布局修改**

将 `header` 中包裹 API 标题的纵向容器改为同行组合：主标题保持 17pt 半粗圆体，副标题保持 11.5pt 次要色，并共用首行文字基线；订阅页套餐徽标继续跟随主标题。

- [x] **Step 3: 升级发布版本**

将 `CFBundleShortVersionString` 改为 `1.19.2`，将 `CFBundleVersion` 改为 `85`。

- [x] **Step 4: 验证视觉与构建**

分别渲染浅色、深色 API 页，确认副标题同行、文字无遮挡、右侧更新时间未位移；运行相关测试并执行 `./make-dmg.sh --rebuild`。

- [x] **Step 5: 验证发布物**

对新 DMG 运行 `hdiutil verify`，对 App 运行 `codesign --verify --deep --strict`，用 `lipo -archs` 确认 `x86_64 arm64`，并确认 `dist/` 只保留 1.19.2 DMG。
