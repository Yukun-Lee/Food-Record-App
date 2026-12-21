# 食物预置插画

`food-atlas.png` 是 App 随安装包提供的九宫格透明插画，不需要联网下载。

布局为：米饭、肉类、鸡蛋；鱼类、蔬菜、水果；饮品、面食、通用餐食。客户端按食物名称和 AI 分类选择图片；图片仅作类别示意，不代表用户拍摄的实际食物。后续可增加更具体的品种或替换图集。

另存 `tea.png` 与 `luncheon-meat.png`，优先用于茶和午餐肉等已匹配名称，避免这些食品只显示通用饮品或肉类插画。

补充图片仍由内置 imagegen 生成，提示词分别为：

One small clean 2D hand-painted gouache cartoon of a white ceramic cup filled with amber tea, viewed at a slight angle from above. A small green leaf beside the cup, no steam. Muted natural colors, soft shading, clean recognizable food illustration for a nutrition app. Centered isolated subject in central 75% of a square, generous transparent padding, transparent background. No text, logo, watermark, other objects.

One small clean 2D hand-painted gouache cartoon of two thick rectangular slices of cooked pinkish brown luncheon meat, slightly overlapping, viewed at a slight angle from above. Muted appetizing natural colors, soft shading, clean recognizable food illustration for a nutrition app. Centered isolated subject in central 75% of a square, generous transparent padding, transparent background. No text, logo, watermark, plate, garnish or other objects.

生成方式：Codex 内置 imagegen。原始提示词如下。

Use case: stylized-concept. Asset type: ONE square food illustration atlas / sprite sheet for a minimalist Chinese nutrition app, divided into an EXACT 3 by 3 invisible grid, nine evenly spaced equal square cells. Transparent background, no cell borders, no text, no labels, no logo. A single centered small cartoon food illustration entirely within the central 70% of EACH cell with generous transparent padding, soft hand-painted 2D gouache style with subtle natural shading, clean recognizable forms, muted appetizing colors, identical scale and perspective. Exact row-major arrangement: top row: a white ceramic bowl of steamed white rice; a cooked chicken drumstick; one golden fried egg with orange yolk. Middle row: a whole cooked fish on a tiny white plate; a cluster of broccoli and sliced carrot; a red apple with one leaf. Bottom row: a transparent glass of milk; a bowl of noodles; a simple ceramic dinner plate holding rice, vegetables and meat as a generic meal. Do not add cutlery or decorative doodles. Keep each subject isolated and away from cell edges. Square image.


## 0.4 常见食物扩充

新增六张透明九宫格，共 54 个常见食物与形态插画：vegetables.png、proteins.png、staples.png、fruit.png、basics.png、dishes.png。各格从左到右、从上到下对应 `lib/food_catalog.dart` 的 foodSheets；总览、原始提示词和生成文件路径保存在 [generation-v0.4.json](generation-v0.4.json)。全部使用 Codex 内置 imagegen 生成；proteins.png 另经同一工具清理纸质背景，保留透明背景。新素材只作展示，不能作为真实照片或营养依据。

名称优先于 AI 的宽泛 category：专属菜品 → 食材形态/别名 → 主食材 → 类别示意/通用占位。混合菜无专属图时展示主食材，并标“主食材示意”。用户修改名称后即时重选图片。烹饪名称中的“水”不会匹配饮品；虾仁、鸡丁、南瓜、西兰花分别有独立图。完整整餐照片仍单独抠图，明细不作逐物分割。
