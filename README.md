# 食记 · AI 饮食记录 App

软件工程课程项目。Flutter 手机端 + FastAPI 后端 + SQLModel / SQLite；安卓先行，iPhone 后续真机验证。

## 安卓调试安装包

`deliverables/food-journal-v0.4-debug.apk` 对应先前的 0.4 版本。叠放餐卡与目标设置已更新到源代码，真机安装需使用新构建。相机权限、实拍和双向滑动仍待安卓真机回归。

## 当前实现

- 用户名密码注册、登录、服务端会话和退出；密码 Argon2 哈希，数据库只保存会话令牌的 SHA-256 摘要。
- 中间加号进入统一记录页：实时相机、相册选图、文字 AI 估算、逐项手动填写；估算后确认保存。
- C 极简营养界面、宽松表单、暖色贴纸底板、54 种新增预置食物图；每餐固定卡片左右滑动，食物明细独立上下滚动。
- 目标设置支持按账号保存每日热量、蛋白质、脂肪和碳水目标。首页及日、周、月、年趋势按日期使用当时生效的目标；年趋势的目标对照使用同时有摄入和目标的有效记录日。
- 用户修正、补充、移除食品，按日期与餐次保存；历史编辑删除和每日汇总。
- 记录与原图均校验当前账号归属，未公开挂载图片目录。
- 无 AI 密钥时返回明确的 503 提示；手动记录可独立使用，不产生虚构识别结果。

## 启动后端

在项目根目录执行：

```sh
cd backend
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.lock.txt
[ -f .env ] || cp .env.example .env
.venv/bin/python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

首次准备环境后，后续启动只需运行最后一条；已有 `.env` 时不要重新复制模板，否则会清空已填写的密钥。若 8000 端口已有本项目服务，请先使用现有服务，或明确停止旧服务后再重启。接口文档为 `http://127.0.0.1:8000/docs`，健康检查为 `/health`。

数据库和规范化后的图片保存在 `backend/data`，不提交版本控制。`DATA_DIR` 相对于后端启动目录；备份整个 data 目录即可。不要删除已有数据库后再声称数据仍保留。

## 配置真实 AI

在本机编辑 `backend/.env` 的 `DASHSCOPE_API_KEY`，不要发到聊天或写进 App。默认模型为 `qwen3-vl-plus`，根据账号的区域和可用模型调整 `AI_BASE_URL`、`AI_MODEL`。配置后重启后端。`/health` 只报告是否已配置，不验证密钥有效性。

没有密钥仍可注册登录并手动记录，真实照片估算必须在配置后验证。AI 估计不能当作称重测量；修改克数会按比例调整热量和已知营养值，保存前可再次修正。整餐抠图在后端本地运行，无需额外 API；模型已随项目保存于 `backend/models`。

## 运行 App

项目内 Flutter 位于 `.tools/flutter`，依赖缓存位于 `.tools/pub-cache`。脚本 `scripts/flutter.sh` 统一设置路径与下载镜像。

```sh
./scripts/flutter.sh doctor -v
cd mobile
../scripts/flutter.sh pub get
../scripts/flutter.sh run
```

安卓真机开启开发者选项与 USB 调试后连接电脑，在手机上确认调试授权。App 登录页展开“连接设置”，输入手机可访问的后端地址，例如 `http://192.168.1.10:8000`。示例地址应替换为电脑实际 IP；手机与电脑需要网络互通。安卓模拟器访问本机后端使用 `http://10.0.2.2:8000`。

调试构建允许 HTTP，正式发布应使用 HTTPS，发行配置没有全局放开明文网络。首次安装包使用：

```sh
cd mobile
../scripts/flutter.sh build apk --debug
```

输出为 `mobile/build/app/outputs/flutter-apk/app-debug.apk`。只有构建成功并在目标设备安装运行后，才算完成安装包验证。

## 检查

```sh
# 从“project”的上级目录运行后端测试（测试使用 project.backend 包路径）
project/backend/.venv/bin/python -m pytest project/backend/tests -q
cd project/mobile
../scripts/flutter.sh analyze
../scripts/flutter.sh test
```

后端测试使用临时数据库；AI 接口测试使用明确标记的测试替身，不是模型效果评测。真实 AI、安卓拍照权限和 iPhone 签名需要分别验证，测试通过不能替代这些验证。

本轮改动的验证结果和剩余事项见 [餐食卡片与营养目标验收](docs/meal-goals-verification.md)。

## 课程材料

原始模板位于项目上级的 `大作业要求`，保持原样。`docs/architecture.md` 记录当前接口与数据库结构，`docs/progress.md` 记录实际完成和验证状态。最终 Word 报告应基于真实实现、实际测试与截图填写。

## 电脑预览

从项目根目录分别启动后端和预览服务；当前预览地址为 [食记电脑预览](http://127.0.0.1:8080)。电脑可验证相册、文字/手动记录和趋势；相机受浏览器权限与安全上下文限制。

```sh
# 后端在另一个终端按前文启动
backend/.venv/bin/python scripts/preview.py
```

更新预览构建：

```sh
cd mobile
../scripts/flutter.sh build web --no-web-resources-cdn --no-wasm-dry-run --dart-define=API_BASE_URL=http://127.0.0.1:8080/api
```

如浏览器曾保存旧后端地址，请在登录页“连接设置”中改为 `http://127.0.0.1:8080/api`。安卓手机仍应填写电脑可访问的局域网地址，不能填写手机自身的 127.0.0.1。
