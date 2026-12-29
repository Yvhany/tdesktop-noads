# tdesktop-noads

用 GitHub Actions 构建 **官方 Telegram Desktop** 的 Windows x64 版本，只做一处修改：不请求、不显示赞助广告（sponsored messages）。

- 上游：https://github.com/telegramdesktop/tdesktop （GPL-3.0），默认标签 `v7.5.4`
- 唯一补丁：`patches/0001-disable-sponsored-messages.patch`
- 工作流：`.github/workflows/build.yml`（`workflow_dispatch` 手动触发，也可改默认版本后重跑）

## 改了什么

仅修改 `Telegram/SourceFiles/data/components/sponsored_messages.cpp` 中的三个判断函数，使它们恒返回 `false`：

| 函数 | 原含义 | 修改后 |
|---|---|---|
| `canHaveFor(History*)` | 频道、机器人会话可以出现赞助消息 | `return false;` |
| `canHaveFor(HistoryItem*)` | 频道普通消息可挂赞助消息 | `return false;` |
| `isTopBarFor(History*)` | 机器人会话顶部栏显示广告条 | `return false;` |

三个函数是 `request()` / `inject()` / `injectState()` / `append()` / `hasUnshownFor()` 等所有广告入口的共同前置判断，因此广告既不会被请求，也不会被渲染。协议、加密、登录、UI 其余部分与官方完全一致。

## 其他与官方发布的差异（构建选项，非代码改动）

- `DESKTOP_APP_DISABLE_AUTOUPDATE=ON`：避免自编译版本被官方自动更新覆盖回带广告的官方 exe；
- 只构建 Release x64，产物为便携目录（`Telegram.exe`），不是安装器。

## 前置条件

1. 仓库需为 **private**（保护构建产物与历史）。
2. 在仓库 `Settings → Secrets and variables → Actions` 有两个 secret：
   - `TDESKTOP_API_ID`
   - `TDESKTOP_API_HASH`

   本仓库使用的是官方 `win.yml` 中 `"Use the open credentials."` 那组公开凭据（自 2022-12-08 提交 `23150d4e2a` 起，官方 nightly 分支构建在用）：
   `api_id=611335`、`api_hash=d524b414d21f4d37f08684c1df41ac9c`。
   若将来官方轮换/限制这组凭据，可换成自己在 https://my.telegram.org 申请的值（对应 secret 名不变，无需改工作流）。
3. 使用手动触发（`Actions → Build Telegram Desktop without sponsored messages → Run workflow`）。

## 缓存

工作流用 `actions/cache/restore@v4` + `actions/cache/save@v4` 缓存 `TBuild\ThirdParty` 与 `TBuild\Libraries\win64`（key 按版本区分），且保存步骤带 `if: always()`：即使某个依赖阶段失败，已完成阶段也会入缓存，重跑时 `prepare.py` 会按各阶段 `cache_keys` 跳过它们。GitHub 单仓库缓存上限 10 GB，若超限导致某一项保存失败，不影响构建本身（最坏情况是下次从头编译对应部分）。

## 已踩过的坑

- `prepare.py` 没有 `skip-debug` 选项（只有 `skip-release`），因此无法只准备 Release 依赖，必须两套都编译。
- 托管 runner 镜像里 VS 2026 的 14.44 工具集默认不带 ATL/MFC，`breakpad` 阶段会因缺 `atlbase.h` 失败；工作流已加装 `Microsoft.VisualStudio.Component.VC.14.44.17.14.ATL / .MFC / .x86.x64`。

## 构建过程（在 GitHub 托管 runner 上完成，不动本机）

1. 清理 runner 磁盘；
2. 下载 `tdesktop-<version>-full.tar.gz`（含子模块）到 `TBuild\tdesktop`；
3. `git apply` 唯一补丁；
4. 用 MSVC v143 14.44 工具集 + Windows SDK 10.0.26100 初始化环境；
5. `prepare\win.bat silent`：下载并静态编译 Qt、OpenSSL、FFmpeg、libvpx、WebRTC 等依赖（`prepare.py` 只提供 `skip-release`，没有 `skip-debug`，故 Debug/Release 两套库都会构建，冷启动约 2–4 小时）；
6. `configure.bat x64 ...` + `cmake --build ..\out --config Release --target Telegram`；
7. 打包 `artifact/Telegram-noads-<version>-win64.zip`，上传 artifact 并发布到 Release（tag `noads-<version>`）。

## 使用

1. 下载 Release 中的 zip 并解压到任意目录（例如 `C:\APPs\Telegram-noads`），不要覆盖官方安装目录；
2. 运行 `Telegram.exe`，按提示用手机号/二维码登录。自编译版本与官方客户端使用同一数据目录 `%APPDATA%\Telegram Desktop`，**启动前先完全退出官方客户端**，并建议先备份该目录；
3. 官方客户端可保留用于回退；两者共用同一份本地会话数据，不能同时运行。

> 说明：这是对官方代码的自定义构建，非 Telegram 官方发布；上游升级后需更新 `version` 重新构建。
