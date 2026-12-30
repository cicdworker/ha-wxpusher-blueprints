# 换电池前，每天看一张清单

门磁还剩 20%，温度计还剩 8%，另一个传感器断了线。今晚需要看两块电池，另外查一个断线设备。这个蓝图会把两组实体 ID 分开列在 Home Assistant 的同一条本地通知里。只有第一组有内容时，才执行你选的额外动作。

[导入 v0.4.0](https://my.home-assistant.io/redirect/blueprint_import/?blueprint_url=https%3A%2F%2Fgithub.com%2Fcicdworker%2Fha-wxpusher-blueprints%2Fblob%2Fv0.4.0%2Fbattery_digest.yaml) · [先看蓝图](battery_digest.yaml) · [离线测试](check_battery.py) · [English](#english)

## 先用两个数字演练

1. 使用 Home Assistant Core 2024.10.0 或更高版本。在「设置 → 设备与服务 → 辅助元素」创建两个[数字辅助元素](https://www.home-assistant.io/integrations/input_number/)，范围 0 到 100，步长 1，单位都填半角 `%`。分别设为 20 和 8。
2. 打开蓝图文件先检查内容。点上面的导入按钮，或者在「设置 → 自动化与场景 → 蓝图」按[导入说明](https://www.home-assistant.io/docs/automation/using_blueprints/)粘贴下方地址。已有同名蓝图时先检查，避免覆盖其他自动化。
3. 从蓝图创建一条自动化，选刚才两个数字，阈值用 20。将每天检查时间设为 Home Assistant 所在时区的两三分钟后，**额外动作留空**，保存并启用。等待定时触发。直接点「运行动作」会被跳过。
4. 在 Home Assistant 的通知栏打开「每日电池检查」。想继续试下一行，先改变数字，再把同一条自动化的时间改到下一个尚未到来的时刻并保存。每轮都等时间触发。

```text
https://github.com/cicdworker/ha-wxpusher-blueprints/blob/v0.4.0/battery_digest.yaml
```

| 第一项 | 第二项 | 时间到后看本地通知 | 如已配置，额外动作执行几轮 |
| --- | --- | --- | --- |
| 20 | 8 | 低电量 2 项，共用一条通知 | 1 |
| 21 | 8 | 原通知更新，只剩第二项 | 1 |
| 21 | 80 | 这条自动化的旧通知清除 | 0 |
| 0 | 80 | 只有第一项，零是有效读数 | 1 |

演练结束后先停用。把两个辅助元素换成你想看的真实传感器，改回每天合适的时间，再启用。没有设置额外动作时，以上步骤都不需要令牌。

## 接入真实电量

只选设备类别为 `battery`、单位为 `%` 的电量传感器。电压、湿度、开关型低电量告警都不适用。读数等于阈值也算低电量。失联、未知、非数字、超出 0 到 100 范围及单位不符的项目列入「无法判断」。仅有这类项目时会更新本地通知，不触发额外动作。

这是一次[定时检查](https://www.home-assistant.io/triggers/time/)。用的是检查时 Home Assistant 记录的数值，无法识别仍显示旧百分比的离线设备。低电量一直持续，明天到点还会提醒。多个设备一起低电量，在同一条自动化的一次检查中只执行一轮额外动作。若配两条自动化，就会分别执行。检查时主机停机或正在重启，错过的检查不会补发。请保留原有设备告警。

## 可选，把一条固定短句送到自己手机

只在你控制的可信实例中操作。在 WxPusher 客户端「我的 → SPT」获取个人推送令牌。这里的手机消息不会拼接设备 ID、读数或数量。设备清单只用于本地通知，能查看本地通知或自动化跟踪记录的人也可能看到清单。

先备份配置。在本机 `secrets.yaml` 加入以下内容，在本机将 `REPLACE_LOCALLY` 换成自己的个人令牌。[私有配置文件](https://www.home-assistant.io/docs/configuration/secrets/)是明文，需保护文件和备份。不要在蓝图、网址、动作参数、截图或反馈日志中填写或展示令牌。

```yaml
wxpusher_battery_spt: "REPLACE_LOCALLY"
```

在 `configuration.yaml` 加入下方[REST 通知](https://www.home-assistant.io/integrations/notify.rest/)。已有 `notify:` 列表时只追加下面的列表项。若名称被占用，先检查原有通知，避免覆盖。保持 `POST_JSON`、证书校验和指定的 HTTPS 接口。不要把令牌放进查询参数。

```yaml
notify:
  - platform: rest
    name: wxpusher_battery
    resource: "https://wxpusher.zjiecode.com/api/send/message/simple-push"
    method: POST_JSON
    verify_ssl: true
    message_param_name: content
    data:
      spt: !secret wxpusher_battery_spt
      contentType: 1
```

1. 检查配置通过后在合适的时间重启 Home Assistant。确认接收账号属于自己。
2. **下一步会实发。** 在「开发者工具 → 动作」单独运行一次下方动作。到本人手机收件列表核对短句和时间。动作执行完毕不能证明手机已收到。未确认收件就先停下，不要连续重试。
3. 确认收件后编辑自动化，在「有低电量时的额外动作」只添加一次同名动作，消息用下方固定短句。不加模板、标题、附件或其他参数。保存并启用。以后每次定时检查发现低电量，都会尝试发一次。没有额外重试或送达保证。

```yaml
action: notify.wxpusher_battery
data:
  message: 有设备电量较低，请查看 Home Assistant 通知。
```

能调用这个通知动作的人可以自定义消息，只在授权给可信操作者的环境中启用。检查 HTTP 调试、第三方日志采集和备份设置。不要分享未经检查的日志。这里用的是命名的 `notify` 动作。[Core 2024.10.0 的 REST 命令实现](https://github.com/home-assistant/core/blob/2024.10.0/homeassistant/components/rest_command/__init__.py#L145-L160)会在部分日志中记录请求正文。把令牌移入 `secrets.yaml` 无法防止运行时日志记录。

## 停用和复核

只想保留本地提醒时，清空额外动作并保存。要完全停用，先关闭自动化，在通知栏清除旧提示。确认没有其他引用后，才考虑移除自己的测试辅助元素、通知平台列表项及对应密钥配置。

蓝图和说明由 AI 辅助编写。使用 Python 3.12 与 Home Assistant Core 2024.10.0 的独立内存实例，验证蓝图输入、定时回调、模板、脚本和本地通知。通过本地文本验证了蓝图导入解析。时钟使用模拟回调，手机动作使用本地替身。另用模拟传输测试 REST 通知的配置与请求，检查 5 种 HTTP 响应下该模块的日志，未发现合成令牌或消息正文。此项不覆盖其他组件或外部日志系统。1,728 组读数组合通过，另覆盖手动运行、重复选择、单位错误与不同自动化互不清除。未在用户界面导入、连接实际传感器或实发。若已有隔离的同版本开发环境，审阅代码后可在仓库目录运行 `python -I -B check_battery.py`。

## English

Import the reviewed blueprint into Home Assistant Core 2024.10.0 or later. Pick two input number helpers with unit `%`, set them to 20 and 8, keep the threshold at 20 and leave extra actions empty. Set the check a few minutes ahead in the Home Assistant time zone. Wait for the actual trigger. Manual runs are ignored.

Both helpers should appear in one local notification. Change them to 21 and 80 and schedule a second check. The previous notice should clear. Then switch to battery sensors reporting percentages and choose your daily time. Invalid readings are listed locally and never count as zero. Extra actions run once per check if any valid level is at or below the threshold. Continued low levels can alert again the next day. No catch-up on missed checks. No live delivery was tested.
