# 食记架构（0.4）

App 上传图片到后端，后端检查会话、验证图片并去除 EXIF 信息后调用视觉 AI。用户确认数据后，后端在同一事务保存餐次与食品；每日合计直接根据当前食品数据生成，不维护容易过期的缓存总数。

```mermaid
flowchart LR
  A[Flutter 安卓 App] -->|Bearer 会话| B[FastAPI 接口]
  B --> C[认证与归属检查]
  C --> D[SQLModel 与 SQLite]
  C --> E[图片规范化]
  E --> F[百炼视觉 API]
  F --> G[结构化结果校验]
  G --> A
```

## 数据库

| 实体 | 主键与主要字段 | 关联 |
| --- | --- | --- |
| User | id、唯一 username、password_hash | 一个用户有多个会话、餐次与识别记录 |
| LoginSession | token_hash、expires_at | user_id → User |
| Analysis | UUID id、image_name、items_json | user_id → User |
| Meal | id、day、meal_type、note | user_id → User，analysis_id → Analysis，可为空 |
| Food | id、name、grams、calories、protein、fat、carbs、category | meal_id → Meal |

食品份量为正数且不超过 10000 克，热量在 0—50000 kcal，禁止非有限数值；一餐 1—50 项食品。支持早餐、午餐、晚餐、加餐。记录修改会完整替换食品明细，事务提交后汇总同步反映变化。用户名采用 3—32 位英文字母、数字或下划线，统一小写；密码 8—128 位。

## 接口

| 方法与路径 | 作用 | 权限 |
| --- | --- | --- |
| GET /health | 状态与 AI 配置标记 | 无需登录 |
| POST /auth/register | 创建账号 | 无需登录 |
| POST /auth/login | 获取 24 小时会话 | 无需登录 |
| GET /auth/me | 当前账号 | 登录 |
| POST /auth/logout | 撤销当前会话 | 登录 |
| POST /analyses | 上传不超过 8 MB 的图片并估算 | 登录 |
| GET /analyses/{id}/image | 读取规范化的原图 | 图片所属账号 |
| GET /analyses/{id}/sticker | 获取整餐透明白边贴纸 | 图片所属账号 |
| POST /meals | 保存餐次与食品 | 登录，引用的识别记录须归本人 |
| GET /meals?day=YYYY-MM-DD | 按日查询，可分页 | 仅本人 |
| GET /meals/{id} | 查询单条记录 | 仅本人 |
| PUT /meals/{id} | 更新记录和全部食品 | 仅本人 |
| DELETE /meals/{id} | 删除餐次及食品明细 | 仅本人 |
| GET /summary?day=YYYY-MM-DD | 日汇总 | 仅本人 |
| POST /estimates/text | 1—1000 字符文字估算，仅返回候选食品，不自动保存 | 登录 |
| GET /trends?period=week&anchor=YYYY-MM-DD | 日/周/月/年当前营养聚合 | 仅本人 |

不属于当前账号的资源返回 404。凭据失效返回 401；输入或图片无效返回 422；图片超限返回 413；AI 未配置返回 503，上游错误返回 502，超时返回 504。上传支持 JPEG、PNG、WebP，最大边缩至 1600 像素并转为 JPEG。

会话使用随机不透明令牌，服务端保存摘要以支持退出立即撤销。客户端使用系统安全存储保存令牌。后端从 `.env` 读取模型密钥，客户端不接触该密钥。当前是课程开发版本，正式联网发布前需完成 HTTPS 部署、账号及 AI 调用限流、持久化备份与日志策略。

## 0.3 图片显示

原照片在后端通过本地 U²-Net-p ONNX 预测整餐前景，并添加白色轮廓；它与视觉大模型返回的食品营养明细分别处理。客户端逐项食品使用随包保存的插画，整餐贴纸和原图均经鉴权读取；失败时退回原图。预置素材与模型来源分别见 mobile/assets/food/README.md、backend/models/README.md。


## 0.4 记录入口与统计

客户端相机在输入模式、打开相册/确认页、后台与离开页面时释放；返回前台且相机模式需要预览时重新初始化。照片先修正方向、长边缩至 1600 并转 JPEG，后端再次验证。文字估算与图片估算共用结构化结果校验，文字不创建 Analysis。确认保存前只留当前会话草稿；不承诺 App 被系统杀死后的草稿恢复。新增依赖 camera、image，锁定结果在 pubspec.lock。

趋势直接查询本人 Meal/Food，不写入汇总缓存。日图按四个餐次合计，周图周一至周日，月图按自然日，年图每月按每天先合计再求日均。某日任一食物缺少某营养值，该日此指标不进入年度均值分母；其他指标照常统计。返回 recorded_day_count 和各指标 valid_day_count。无记录=null，真实零值=0，未来日期单独标记且不统计。编辑、移日、删除后的下一次查询立即反映变化。

餐食页通过 PageView 切换固定大小卡片，餐内食品用独立 ListView/ScrollController；账号和数据库结构未因本轮增加新的必填字段。目标设置仅占位，不提供目标保存或健康目标计算。
