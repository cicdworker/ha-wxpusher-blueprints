# Home Assistant 提醒蓝图

四种演练都可以先在 Home Assistant 本地完成，不需要令牌。确认时间合适后，再考虑给自己的手机加提醒。

**多台设备需要换电池，怎么只收一条提醒？** [每天定时检查电量](battery-guide.md)。低电量与断线分开列，手机只需一条固定短句。

**可选手机通知的日志提示**  如果你使用 Core 2024.10.0，含令牌的 `rest_command` 请求正文可能出现在错误或调试日志中。请限制日志访问，勿公开原始内容。新蓝图的[手机配置示例](battery-guide.md)采用内置 REST 通知。

**洗衣机停转几秒就提前提醒？** [离线试七种功率曲线](washer-lab.md)。先用同一段模拟读数对比 5 秒和 15 秒的低功率门槛，无需安装 Home Assistant 或连接插座。

**冰箱门开着，门磁刚恢复连接，为什么不提醒？** [离线对比断线和关门](fridge-lab.md)。第 6 秒只改一条记录，看看第 18 秒会发生什么。

**下雨了，晾衣架上还有衣服吗？** [用两个开关演练收衣提醒](rain-guide.md)。雨水连续报湿 5 秒，再看晾衣开关是否一直开着。

| 想验证的情况 | 先用什么演练 | 说明 |
| --- | --- | --- |
| 洗衣机中途停转几秒 | 数字辅助元素 | [运行后持续低功率 · Washer](washer-guide.md) |
| 冰箱开门取物后关上 | 开关辅助元素 | [连续开启才提醒 · Fridge](#fridge) |

[Washer guide in English](washer-guide.md#english) · [Fridge guide in English](#english)

## Fridge

**冰箱门持续打开提醒**

取完牛奶，门开了 6 秒就关好，手机安静。门缝夹住了袋子，门磁持续显示开启，达到设定时间才提醒。持续开着不会按相同间隔重复提醒。门磁必须能识别那条缝。

[导入蓝图 v0.1.0](https://my.home-assistant.io/redirect/blueprint_import/?blueprint_url=https%3A%2F%2Fgithub.com%2Fcicdworker%2Fha-wxpusher-blueprints%2Fblob%2Fv0.1.0%2Ffridge_door.yaml) · [先看蓝图](fridge_door.yaml) · [图文演练](https://juejin.cn/post/7720813617649893411) · [English](#english)

WxPusher 团队独立维护，AI 辅助开发与编写说明。蓝图要求 Home Assistant 2024.10.0 或更高版本。默认只创建一条本地通知，演练无需 WxPusher 账号。选用手机推送时，需自行配置 Home Assistant 的 REST 命令，或复用图文演练中已配置的同名命令。

## 一、先用虚拟开关试 10 秒

1. 打开「设置 → 设备与服务 → 辅助元素」，创建[开关（Toggle）](https://www.home-assistant.io/integrations/input_boolean/)，取名 Fridge Demo，先拨到关。若已启用原教程的自动化，暂时停用那一条，避免重复通知。
2. 审阅上方蓝图后选择导入链接，确认打开的是自己的实例。也可以到「设置 → 自动化与场景 → 蓝图 → 导入蓝图」粘贴下面一行。若出现覆盖已有蓝图的提示，先核对依赖它的自动化并做好备份。

```text
https://github.com/cicdworker/ha-wxpusher-blueprints/blob/v0.1.0/fridge_door.yaml
```

3. 用该蓝图新建一条自动化。选择 Fridge Demo，连续开启填 **10** 秒。「提醒动作」保留默认的 `persistent_notification.create`，核对只有这一项，保存并启用。
4. 手动拨动开关，查看 Home Assistant 的通知栏。不要用「运行动作」代替开关。蓝图用触发器 ID 检查来源，直接手动运行整条自动化不会进入对应分支。

| 按顺序演练 | 预计新增本地通知 |
| --- | --- |
| 开 6 秒，关 3 秒，再开 6 秒后关闭 | 0 条，两次开启不累加 |
| 开 25 秒后关闭 | 1 条，约第 10 秒出现，第 20 秒不重复 |
| 再开 12 秒后关闭 | 1 条，前次关闭后已重新计时 |

如果只需要本地通知，直接跳到第三节。

## 二、可选，将同一条提醒送到手机

从 [WxPusher 官网](https://wxpusher.zjiecode.com/?utm_source=github&utm_medium=integration&utm_campaign=ha-door-blueprint-202612&utm_content=home) 安装客户端并登录，在「我的 → SPT」查看[个人推送令牌](https://wxpusher.zjiecode.com/docs/spt.html)。以下步骤适合给自己发固定文字。只在可信设备上编辑私有配置，先备份。**不要把令牌填入蓝图、自动化、动作参数、网址、截图或问题反馈。**

若已按图文演练配置 `rest_command.wxpusher_fridge`，核对收件人和固定文字后直接复用，跳过下方两段配置。

在 Home Assistant 配置目录的 `secrets.yaml` 里加入以下内容。仅在本机将 `REPLACE_LOCALLY` 换成自己的完整令牌。文件仍为明文，请限制它和备份的访问权限。

```yaml
wxpusher_fridge_body: >-
  {"spt":"REPLACE_LOCALLY","content":"冰箱门长时间未关，请检查门缝。"}
```

在同目录的 `configuration.yaml` 中加入这条 [REST 命令](https://www.home-assistant.io/integrations/rest_command/)。已有 `rest_command:` 时只合并缩进的子项，保留其余命令。不要将 `!secret` 写入自动化编辑器。

```yaml
rest_command:
  wxpusher_fridge:
    url: "https://wxpusher.zjiecode.com/api/send/message/simple-push"
    method: POST
    content_type: "application/json"
    payload: !secret wxpusher_fridge_body
    timeout: 10
```

检查配置，确认通过后选择合适时间重启 Home Assistant。此命令需要实例可以通过 HTTPS 访问 WxPusher。它只使用令牌和固定文字，发送时间与内容仍会透露部分家庭活动。

**以下测试会尝试真实发送提醒。** 确认收件人知道这是演练。打开「开发者工具 → 动作」，调用一次 `rest_command.wxpusher_fridge`，无需额外参数。先在同一账号的手机消息列表里核对时间和「冰箱门长时间未关，请检查门缝。」。若能看到响应，顶层及唯一目标的 `code` 均为 `1000` 表示任务已受理，仍需检查实际收件。请勿公开原始响应、自动化跟踪或日志。

编辑**刚才那条**蓝图自动化。保持虚拟开关和 10 秒设置，在「提醒动作」里保留原本地通知，再加一个「执行动作」，选择 `rest_command.wxpusher_fridge`，不填写数据，保存。若找不到该动作，先核对配置和重启结果。让测试开关从关变开，保持 12 秒再关闭。这次应有一条新增本地通知和一条新增手机消息。手机列表中有消息但没有横幅时，再查静音和系统通知权限。

## 三、换成门磁与日常时长

在「开发者工具 → 状态」确认冰箱门磁为 `binary_sensor`，开门时原始状态是 `on`，关好是 `off`。若门没有关严就显示 `off`，先调整安装位置。关好门后，编辑同一条自动化，换成该门磁，把 10 换为 **120 秒**，保存。以后每次关好再开都会重新计时。

- 计时期间重启 Home Assistant 或重载自动化，等待会清零。已经开着的门不会因此补发。
- 只有 `off` 到 `on` 的变化才开始计时。从未知或不可用直接回到开启不触发，离线时开门可能漏报。动作执行前还会再确认仍然开启。
- 网络失败不自动重试。超时后先看手机列表。上一次动作未结束时，`single` 模式会跳过重叠触发。
- 要恢复仅本地提醒，从动作列表中移除 REST 命令并保留本地通知，保存。要暂停全部提醒，停用这条自动化。先确认没有其他规则引用，再考虑删除命令和专用配置。修改后检查配置，按需重启。

## English

[Import v0.1.0](https://my.home-assistant.io/redirect/blueprint_import/?blueprint_url=https%3A%2F%2Fgithub.com%2Fcicdworker%2Fha-wxpusher-blueprints%2Fblob%2Fv0.1.0%2Ffridge_door.yaml) · [Review YAML](fridge_door.yaml)

The WxPusher team maintains this independent, AI-assisted blueprint. It requires Home Assistant 2024.10.0 or later. The default route creates a local persistent notification. No phone account is needed to rehearse.

1. Create a Toggle helper under Settings → Devices & services → Helpers and turn it off. Pause older automations for this same exercise. Review the file, then follow the import link or paste the GitHub URL in section one into Settings → Automations & scenes → Blueprints → Import blueprint. Check before overwriting an existing blueprint.
2. Create an automation from the blueprint. Pick the helper, set 10 seconds, and keep only the default local action. Save and enable. Toggle it twice for 6 seconds with 3 seconds off in between. Expect no reminder. Leave it on for 25 seconds and expect one reminder at about 10 seconds. Close and reopen for 12 seconds to get another. The Choose block requires the actual trigger ID. Run actions will not perform this test.
3. For optional phone delivery, sign in to the app from [WxPusher](https://wxpusher.zjiecode.com/). Find your personal token under Me → SPT. Back up your private configuration. Reuse the existing `rest_command.wxpusher_fridge` from the tutorial or use the two YAML snippets in section two. Save the first in `secrets.yaml`, replacing `REPLACE_LOCALLY` there only. The fixed Chinese message asks you to check the fridge door. Merge the second into `configuration.yaml` and avoid duplicate keys. Keep tokens out of blueprints, URLs, action fields, screenshots and logs. Protect the plaintext file and backups. Check the configuration and restart when appropriate.
4. **This step attempts real delivery.** Confirm the recipient and run `rest_command.wxpusher_fridge` once with no parameters in Developer tools → Actions. Check the app inbox and timestamp. API acceptance does not establish receipt. In the same automation, keep the local action and add the configured REST action once with no data. Save, toggle on for 12 seconds and switch off. Expect one new local and one new phone message. The fixed body sends no entity IDs, but timing and text reveal some activity.
5. Confirm the physical contact reports `off` closed and `on` open. Close the door, select that contact, and set 120 seconds. A sustained opening triggers once. Restarts and automation reloads reset pending timers. Already-open doors and transitions from unknown or unavailable can be missed. Overlapping runs are skipped and delivery is not retried. To return to local alerts, remove the REST action and save. Disable the automation to stop both.

## 离线验证 / Offline verification

在源码根目录运行 `ruby check_blueprint.rb`。用 Ruby 3.2.2 验证 YAML 结构、输入引用、默认本地动作和 10 组模拟计时场景。未在实际 Home Assistant 实例导入、连接门磁、实发或核对设备收件。

Run `ruby check_blueprint.rb` from the repository root. The checks parse YAML and model ten timing scenarios. They do not validate a live Home Assistant import or device delivery.

[导入说明 / Import](https://www.home-assistant.io/docs/automation/using_blueprints/) · [输入 / Selectors](https://www.home-assistant.io/docs/blueprint/selectors/) · [状态触发器 / State trigger](https://www.home-assistant.io/triggers/state/) · [触发来源 / Trigger ID](https://www.home-assistant.io/conditions/trigger/) · [私有配置 / Secrets](https://www.home-assistant.io/docs/configuration/secrets/)
