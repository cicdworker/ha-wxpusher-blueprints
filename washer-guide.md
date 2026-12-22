# 洗衣机中途停转，怎样让手机再等一会儿？

[导入 v0.2.0](https://my.home-assistant.io/redirect/blueprint_import/?blueprint_url=https%3A%2F%2Fgithub.com%2Fcicdworker%2Fha-wxpusher-blueprints%2Fblob%2Fv0.2.0%2Fwasher_finished.yaml) · [阅读蓝图](washer_finished.yaml) · [English](#english)

洗衣机泡衣服时也会安静下来。先让功率持续高过运行线，确认它已经工作，再看低功率维持了多久。中途短暂停转后重新运转，低功率计时从头开始。闲置一整天也不会单凭低读数启动提醒。

WxPusher 团队独立维护，AI 辅助开发与编写。需要 Home Assistant 2024.10.0 或更高版本。先用数字模拟功率，无需插座、外部账号或手机。默认只创建 [Home Assistant 本地通知](https://www.home-assistant.io/integrations/persistent_notification/)。

## 用一个数字试出三种情况

1. 在「设置 → 设备与服务 → 辅助元素」创建[数字辅助元素](https://www.home-assistant.io/integrations/input_number/)，取名 Washer Demo。范围设为 0 到 100，步长 1，显示方式选输入框，初值调到 **0**。以下数字都按瓦理解。
2. 审阅蓝图后点击上方导入链接，确认目标是自己的实例。也可在「设置 → 自动化与场景 → 蓝图 → 导入蓝图」粘贴下面的地址。如提示覆盖，先检查受影响的自动化并备份。

```text
https://github.com/cicdworker/ha-wxpusher-blueprints/blob/v0.2.0/washer_finished.yaml
```

3. 从蓝图新建自动化，选择 Washer Demo。沿用默认参数，即功率**大于 10 W 连续 10 秒**，随后**低于 3 W 连续 15 秒**。提醒动作只保留 `persistent_notification.create`。保存并启用。
4. 按表逐行更改数字，提交每次输入后再计时。查看 Home Assistant 通知栏。请实际操作数字辅助元素，手动点「运行动作」缺少蓝图要求的触发来源。

| 操作顺序 | 预计本地提醒 |
| --- | --- |
| 0 保持 20 秒，再改成 1 保持 20 秒 | 无。还没确认过运行 |
| 30 保持 6 秒，改成 1 保持 20 秒 | 无。运行太短 |
| 30 保持 12 秒 → 1 保持 6 秒 → 30 保持 12 秒 → 1 保持 30 秒 | 只在最后一次调到 1 后约 15 秒出现一条。继续保持 1 不会重复 |
| 再把 30 保持 12 秒，改成 3 保持 20 秒，再改成 1 保持 18 秒 | 3 恰好等于待机线，直到改成 1 后约 15 秒才再出现一条 |

## 换成已有的功率传感器

只选已有插座的**瞬时功率**实体，设备类别为 `power`，在状态属性中核实单位为 `W`。蓝图不会换算 kW，也不能使用累计耗电量 kWh。它只读取功率，不开关电器。

先观察几次完整洗衣过程。比如待机通常为 1 到 2 W，确实有一段运行功率能持续高于 10 W 超过一分钟，中途最长低于 3 W 的暂停为 4 分钟。可以先试运行线 10 W、运行 60 秒、待机线 3 W、低功率 360 秒。**这组值仅演示如何选择参数。** 待机线要高于实际待机功率且低于运行线。低功率时长要覆盖浸泡、换水等中途暂停，并给采样间隔留余量。若两条线设反或相等，不会开始确认。

等设备闲置再编辑原自动化，替换实体和参数。先用本地通知观察几个程序，确认时机合适再考虑手机提醒。

## 可选，给自己的手机加一条固定提醒

从 [WxPusher 官网](https://wxpusher.zjiecode.com/?utm_source=github&utm_medium=integration&utm_campaign=ha-washer-202612&utm_content=home) 安装客户端并登录，在「我的 → SPT」查看[个人推送令牌](https://wxpusher.zjiecode.com/docs/spt.html)。先备份私有配置。令牌只在自己的设备上写入 `secrets.yaml`，不要填入蓝图、动作参数、网址、截图或反馈。该文件仍是明文，请保护文件和备份。

在 Home Assistant 配置目录的 `secrets.yaml` 增加下方条目。只在本机把 `REPLACE_LOCALLY` 换为完整令牌。

```yaml
wxpusher_washer_body: >-
  {"spt":"REPLACE_LOCALLY","content":"洗衣机功率已持续降低，程序可能结束，请确认。"}
```

在 `configuration.yaml` 增加独立的 [REST 命令](https://www.home-assistant.io/integrations/rest_command/)。如果已有 `rest_command:`，只合并其下的 `wxpusher_washer` 子项，保留其他命令。

```yaml
rest_command:
  wxpusher_washer:
    url: "https://wxpusher.zjiecode.com/api/send/message/simple-push"
    method: POST
    content_type: "application/json"
    payload: !secret wxpusher_washer_body
    timeout: 10
```

检查配置，通过后选择合适时间重启。实例需能通过 HTTPS 访问 WxPusher。该请求只发送令牌和固定文字，时间和文案仍可能透露家庭活动。不要公开原始响应、日志或自动化跟踪。

**以下操作会尝试真实发送。** 确认收件人是自己，在「开发者工具 → 动作」调用一次 `rest_command.wxpusher_washer`，无需参数。打开客户端消息列表核对文字和时间。接口受理后仍需核对实际收件。超时先查收件，蓝图不会自动重试。

在同一条自动化的「提醒动作」里保留本地通知，再添加一次上述 REST 动作，不填写数据。若仍选用 Washer Demo，可从 0 开始，把 30 保持 12 秒，再把 1 保持 18 秒，核对一条新增本地提醒和一条新增手机消息。回到仅本地模式时，移除这条 REST 动作并保存。停用自动化可停止两种提醒。

## 哪些情况下会漏报或误报

- 两段计时都依赖 Home Assistant 看到的状态。读数跨过边界会重新计时，区间内正常波动可继续累计。功率等于运行线或待机线时，不计入对应时长。
- 等待期间出现 `unknown`、`unavailable`、非数值、负数或传感器单位不符，会放弃这一轮。读数恢复后必须重新满足运行条件。传感器若卡在某个看似正常的数值，蓝图无法判断它是否还在更新。
- 从确认运行开始，最多等待 12 小时，低功率确认也要在此期限内完成。同时只运行一轮，中途再次持续高功率不会延长上限。等待超时或重启、重载自动化会丢弃待完成的一轮。启用时若运行条件已成立，需要先退出再重新进入该区间才开始计时。
- 长暂停、断电后报告 0 W 或程序结束后的防皱转动都有可能影响判断。功率只能提示「可能结束」，请以设备实际状态为准。不要依赖此流程保护设备。

## English

[Import v0.2.0](https://my.home-assistant.io/redirect/blueprint_import/?blueprint_url=https%3A%2F%2Fgithub.com%2Fcicdworker%2Fha-wxpusher-blueprints%2Fblob%2Fv0.2.0%2Fwasher_finished.yaml) · [Inspect YAML](washer_finished.yaml)

This independent, AI-assisted blueprint from the WxPusher team requires Home Assistant 2024.10.0 or newer. It reads power and creates a local reminder by default. A low reading alone cannot start a cycle.

1. Under Settings → Devices & services → Helpers, create a Number helper called Washer Demo. Choose input box mode, range 0–100, step 1, and set the value to 0. Review the blueprint and import it into your instance. The GitHub URL above also works in Settings → Automations & scenes → Blueprints → Import blueprint. Check dependencies before replacing an existing blueprint.
2. Create an automation with the helper. Keep the local action and demo defaults. Save and enable. Change the helper itself. Running the actions manually lacks the required trigger ID. Staying at 1 should produce no alert. Setting 30 for 6 seconds and 1 for 20 seconds should also stay quiet.
3. Set 30 for 12 seconds, 1 for 6 seconds, 30 for 12 seconds, then 1 for 30 seconds. Expect one local notification about 15 seconds into the last interval. The demo requires more than 10 W for 10 seconds followed by less than 3 W for 15 seconds. Equality interrupts the respective timer.
4. For everyday use, observe several cycles first. Pick an existing power sensor with device class `power` and unit `W`. Choose an idle threshold above standby draw and below the running threshold. Allow for the longest in-cycle pause and the sampling interval. Set the running duration to reject short spikes. Switch sensors while idle. No appliance control is required.
5. For optional delivery, get the [WxPusher client](https://wxpusher.zjiecode.com/?utm_source=github&utm_medium=integration&utm_campaign=ha-washer-202612&utm_content=home-en) and find your personal token under Me → SPT. Back up your private configuration. Add the first YAML snippet to `secrets.yaml`, replacing the placeholder only there. The fixed Chinese text asks you to check whether the wash has finished. Protect the plaintext file and backups. Keep tokens out of blueprints, screenshots, action fields and URLs. Merge the second snippet into `configuration.yaml` without repeating the top-level key. Validate and restart when appropriate.
6. **This step attempts real delivery.** Confirm the recipient and run `rest_command.wxpusher_washer` once without parameters in Developer tools → Actions. Verify the message and timestamp in the app. The request sends only a token and fixed text, but timing may reveal activity. Keep the local action and add that REST action once in the automation. Remove it to return to local reminders. Disable the automation to stop all alerts. Delivery failures are not retried.

One run waits up to 12 hours after confirming activity. Repeated high readings cannot extend that deadline. Invalid readings, negative values or wrong units cancel the pending run. Restarts and reloads discard progress. If the threshold is already exceeded at setup, a new crossing is needed. Stale readings, long pauses and power loss reported as zero can mislead this estimate. Always check the appliance.

## 离线校验 / Offline checks

运行 `ruby check_washer.rb` 检查 YAML 结构、动作、指南配置和 24 组合成时序。另用 Jinja 3.1.6 和模拟状态函数检查了 5 处模板的 672 组输入。未在实际 Home Assistant 中导入或测试设备收件。

Run `ruby check_washer.rb` for YAML, guide snippets and 24 modeled timing scenarios. A separate Jinja 3.1.6 check rendered five templates against 672 sets of simulated inputs. Live Home Assistant import and device delivery remain untested.

[导入 / Import](https://www.home-assistant.io/docs/automation/using_blueprints/) · [模板触发器 / Template trigger](https://www.home-assistant.io/triggers/template/) · [等待与重启 / Troubleshooting](https://www.home-assistant.io/docs/automation/troubleshooting/) · [单次模式 / Modes](https://www.home-assistant.io/docs/automation/modes/) · [私有配置 / Secrets](https://www.home-assistant.io/docs/configuration/secrets/)
