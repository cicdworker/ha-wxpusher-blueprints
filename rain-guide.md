# 下雨时，怎么只在阳台有衣服时提醒？

早上挂好衣服，打开「正在晾衣」。雨水传感器从干变湿并连续报湿 5 秒，Home Assistant 就检查一次晾衣开关。**这个开关也要已经连续开了至少 5 秒**，才会收到提醒。收完衣服把它关掉，下午再下雨就不会打扰你。

![四次独立演练。衣服一直在外面且持续报湿才通知。只湿两秒、中途收好、下雨后才打开晾衣开关都不会通知。](rain-demo.svg)

[离线对照练习](rain-lab.html) · [查看蓝图](rain_laundry.yaml) · [不用设备，在本机跑测试](check_rain.rb) · [English](#english)

WxPusher 团队独立制作，AI 辅助开发与绘图。仅用合成事件离线演练，未在真实 Home Assistant 实例导入、未连接雨水传感器、未实际发送消息。在仓库根目录运行 `ruby check_rain.rb`，可检查蓝图、配置示例并回放 16 组合成事件。

## 没装 Home Assistant，也能先试 28 秒

在上方「离线对照练习」的文件页点 **Download raw file**，保存 `rain-lab.html`。审阅后用浏览器打开这个文件。它是 v0.3.0 发布后新增的独立练习，旧版压缩包里没有。无需设备、账号或令牌。全程只用模拟状态，选完立刻显示结果。

A 组始终在第 2 秒打开晾衣开关，第 6 秒从干转湿，第 11 秒提醒一次。B 组试着只改一个条件。

| B 组选项 | 预期提醒时刻 | 可以核对的细节 |
| --- | --- | --- |
| 晚开两秒 | 无 | 第 11 秒只开了 3 秒。第 13 秒晾够 5 秒也不会补发 |
| 开关中断 | 无 | 第 8 秒关、第 9 秒再开，只算最后连续的 2 秒 |
| 断线后仍湿 | 无 | 第 8 秒断线，先前的等待被取消。第 10 秒从断线变湿不能重新计时 |
| 恢复后又下雨 | 第 17 秒 | 第 10 秒恢复为干，第 12 秒才有新的干转湿 |
| 两次报湿 | 第 11、25 秒 | 第 18 秒报干，第 20 秒重新报湿，于是又检查了一次 |

最后一组保留两段雨水信号，把晾衣开关改成「2 秒开，16 秒收好」。第 25 秒仍然检查，只是这次开关已关，所以只剩第 11 秒一次提醒。现实里收好衣服就把开关关掉。若没有停雨却接连收到提醒，检查传感器有没有短暂误报干。

页面假设动作立即结束，各次开关变化都避开计时到期的瞬间。真实调度和设备收件要另行验证。若想复核 75 种组合，把 [测试文件](check_rain_lab.cjs)、练习网页和 [蓝图](rain_laundry.yaml) 放在同一目录，先审阅文件，再用 Node.js 22 运行 `node check_rain_lab.cjs`。

## 用两个开关试一次

1. 在 Home Assistant 2024.10.0 或更高版本，打开「设置 → 设备与服务 → 辅助元素」，新建两个不同的[开关辅助元素](https://www.home-assistant.io/integrations/input_boolean/)。一个叫「模拟雨水」，另一个叫「正在晾衣」，都先关闭。
2. 先查看蓝图内容。到「设置 → 自动化与场景 → 蓝图 → [导入蓝图](https://www.home-assistant.io/docs/automation/using_blueprints/)」粘贴下面的网址。核对预览再导入。若已有同名蓝图，先检查使用它的自动化，避免覆盖。

```text
https://github.com/cicdworker/ha-wxpusher-blueprints/blob/main/rain_laundry.yaml
```

3. 用这份蓝图创建自动化，第一项选「模拟雨水」，第二项选「正在晾衣」。两项选成同一个开关会跳过提醒。「提醒动作」先只保留默认的本地通知，保存并启用。
4. **按表从上到下连续做**。等一次操作的状态更新后再做下一步。在 Home Assistant 通知栏查看新增的「收衣提醒」。直接点「运行动作」缺少对应的[触发来源](https://www.home-assistant.io/conditions/trigger/)，无法代替这组测试。

| 步骤 | 只动表中指定的开关 | 新增本地通知 |
| --- | --- | --- |
| 1 | 打开模拟雨水，等 7 秒。晾衣仍关着 | 0 条 |
| 2 | 保持湿，打开正在晾衣，等 7 秒 | 0 条，开晾衣不会启动计时 |
| 3 | 关闭模拟雨水，确认变干。再开 2 秒就关掉，等 5 秒 | 0 条，短暂报湿不累加 |
| 4 | 晾衣保持开，打开模拟雨水并保持 12 秒 | 1 条，约第 5 秒出现，持续湿不重复 |
| 5 | 关闭模拟雨水，确认变干。再打开，2 秒后关闭正在晾衣，等 5 秒 | 0 条，已经收衣 |

最后关闭模拟雨水。想试图中的第 4 行，可以从全关开始，打开模拟雨水，2 秒后才打开正在晾衣。第 5 秒检查时只晾了约 3 秒，这次会跳过。再等也不会补发。测试完把两个开关都关好。

## 可选，把同一条提醒送到自己的手机

只有本地演练符合预期再继续。从 [WxPusher 官网](https://wxpusher.zjiecode.com/?utm_source=github&utm_medium=integration&utm_campaign=rain-home&utm_content=guide-home)选择收件端，登录后按[个人推送教程](https://wxpusher.zjiecode.com/docs/spt.html?utm_source=github&utm_medium=integration&utm_campaign=rain-spt&utm_content=guide-spt#get)获取自己的个人推送令牌（SPT）。

先备份配置。只在本机配置目录的 `secrets.yaml` 中加入下段，用自己的 SPT 替换占位符。这个文件是明文，限制文件和备份的访问权限。不要在蓝图、网页编辑器、网址、截图或问题反馈里放令牌。参见 [Home Assistant 私有配置说明](https://www.home-assistant.io/docs/configuration/secrets/)。

```yaml
wxpusher_rain_body: >-
  {"spt":"REPLACE_LOCALLY","content":"请看看晾在外面的衣服。","contentType":1}
```

在 `configuration.yaml` 中配置一条 [REST 命令](https://www.home-assistant.io/integrations/rest_command/)。已有 `rest_command:` 时只合并下面的子项，保留其他命令，避免重名。请求体只含令牌、固定文本和文本类型。文字和时间仍可能透露家庭活动。

```yaml
rest_command:
  wxpusher_rain:
    url: "https://wxpusher.zjiecode.com/api/send/message/simple-push"
    method: POST
    content_type: "application/json"
    payload: !secret wxpusher_rain_body
    timeout: 10
```

1. 检查配置，确认通过后在合适时间重启 Home Assistant。确认两个演练开关都关着。
2. **下一步会真实发送。** 核对是自己的收件端后，到「开发者工具 → 动作」单独执行一次 `rest_command.wxpusher_rain`，无需参数。到手机收件列表核对文字和时间。没有收到就先停在这一步，检查登录账号与本机配置，勿连续重试。
3. 编辑刚才那条自动化，保留本地通知，在它后面只添加一次已配置的 REST 命令，无需参数。保存后先开晾衣，再开模拟雨水并保持 7 秒。这会尝试再发一条。分别核对本地通知和手机新收件，然后关掉两个开关。

## 换成真实传感器，以后每次怎么用？

- 在「开发者工具 → 状态」里核对传感器的原始状态。只选干为 `off`、湿为 `on` 的二元传感器。天气预报、降水量数值和状态相反的设备都不适用。如果刚才添加了 REST 动作，先移除它并保存，观察期间只用本地通知。确认干燥时，把第一项换成传感器，第二项继续用「正在晾衣」。确认传感器可靠后，需要手机提醒再加回 REST 动作。
- 下次挂衣前先看传感器是否为干。挂好就开晾衣，收好就关。可以把这个开关放到仪表盘。忘关会误提醒，忘开会漏提醒。雨水重新从干转湿会再判断一次。短暂报干再报湿也可能重复提醒。
- [状态触发器](https://www.home-assistant.io/triggers/state/)只认 `off → on`。启用时已湿，或从 `unknown`、`unavailable` 直接变湿，都不会开始等待。等待中断线、重启或重新加载自动化会打断计时。恢复后先看实际天气和衣服，确认晾衣开关是否恢复了旧状态。晾衣开关在判断时要满足[持续开启条件](https://www.home-assistant.io/conditions/state/)。避免恰在第 5 秒切换，先后顺序会影响结果。
- 自动化采用单次运行模式。上一次动作还在执行时，新触发可能跳过。蓝图没有自动重试或补发。只想保留本地通知时，移除 REST 动作并保存。要停止所有提醒，停用这一条自动化。

## English

For an offline preview, save the raw [rain lab](rain-lab.html), review it and open it locally. The controls are in Chinese. Choose the fifth preset to see two alerts at 11 and 25 seconds. Change only the first selector to its fourth option to bring the laundry in at 16 seconds. You should see only the first alert. No messages are sent.

Use two different Toggle helpers, both initially off. Import the YAML URL above, select a virtual rain sensor first and a laundry-outside toggle second. Keep the default local action. Turn laundry on, then turn rain on for 2 seconds and off. Expect no alert. Turn rain on again for 12 seconds. Expect one local alert around second 5. Turn both off after testing.

A dry-to-wet transition must last 5 seconds. At that point the laundry flag must also have been on for at least 5 seconds. Late changes do not cause catch-up alerts. Replace only the first helper with a binary rain sensor where off means dry. Switch the flag on when hanging clothes and off when bringing them in. Verify the flag after restarts. A reload or restart interrupts pending timers. A direct transition from unavailable or unknown to wet does not trigger.

For optional personal delivery, use the private configuration above. Keep the token in the local plaintext secrets file and protect backups. Check the configuration before restarting. Running the REST command once with no arguments attempts real delivery. Confirm receipt on your phone before adding that action after the local one. Remove it to return to local reminders. Disable the automation to stop reminders. These examples are AI-assisted and maintained by the WxPusher team. Offline simulation only, with no live import, sensors or delivery.
