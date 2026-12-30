"""Offline Home Assistant Core 2024.10.0 exercise. Python 3.12, no existing instance.

Run with python -I -B check_battery.py in a separate environment with that
version of Core. The clock and optional notification service are test doubles.
"""
import asyncio
from datetime import datetime, timezone
from itertools import product
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from homeassistant.components import persistent_notification as pn
from homeassistant.components.automation.config import AUTOMATION_BLUEPRINT_SCHEMA, PLATFORM_SCHEMA
from homeassistant.components.blueprint.models import Blueprint, BlueprintInputs
from homeassistant.components.homeassistant.triggers import time as time_trigger
from homeassistant.core import Context, HomeAssistant
from homeassistant.helpers.script import Script
from homeassistant.util.yaml import parse_yaml

BLUEPRINT = Path(__file__).with_name("battery_digest.yaml")
GROUP = "automation.battery_demo"
NOTICE = "battery_digest_automation_battery_demo"
IDS = ["input_number.first", "sensor.second", "sensor.third"]
PERCENT = {"unit_of_measurement": "%", "device_class": "battery"}


def prepare(hass, **inputs):
    bp = Blueprint(parse_yaml(BLUEPRINT.read_text(encoding="utf-8")),
                   expected_domain="automation", schema=AUTOMATION_BLUEPRINT_SCHEMA)
    bp.validate()
    data = {"use_blueprint": {"path": BLUEPRINT.name, "input": inputs}}
    selection = BlueprintInputs(bp, data)
    selection.validate()
    cfg = PLATFORM_SCHEMA(selection.async_substitute())
    assert cfg["mode"] == "single" and len(cfg["triggers"]) == 1
    trigger = time_trigger.TRIGGER_SCHEMA(cfg["triggers"][0])
    assert trigger["id"] == "daily_check"
    assert [str(t) for t in trigger["at"]] == [inputs.get("check_at", "19:00:00")]
    return Script(hass, cfg["actions"], "Battery", "automation"), trigger


async def exercise(hass):
    calls = []
    notices = pn._async_get_or_create_notifications(hass)
    extra = []

    async def create(call):
        calls.append("create")
        pn.async_create(hass, **call.data)

    async def dismiss(call):
        calls.append("dismiss")
        pn.async_dismiss(hass, **call.data)

    async def probe(call):
        extra.append(dict(call.data))

    hass.services.async_register("persistent_notification", "create", create)
    hass.services.async_register("persistent_notification", "dismiss", dismiss)
    hass.services.async_register("notify", "wxpusher_battery", probe)
    local, trigger = prepare(hass, batteries=IDS)
    fixed = {"message": "有设备电量较低，请查看 Home Assistant 通知。"}
    action = {"action": "notify.wxpusher_battery", "data": fixed}
    alert, _ = prepare(hass, batteries=IDS + [IDS[1]], threshold=15,
                       check_at="09:15:00", low_actions=[action])

    async def run(script, event=None, group=GROUP):
        calls.clear()
        extra.clear()
        variables = {"this": {"entity_id": group}, "trigger": {"id": "daily_check"}}
        if event is not None:
            variables.update(event)
        await script.async_run(variables, Context())

    def set_reading(index, value, attributes=None):
        attrs = PERCENT if attributes is None else attributes
        if index == 0:
            attrs = {"unit_of_measurement": "%"}
        hass.states.async_set(IDS[index], value, attrs)

    for i, value in enumerate(["21", "20", "unknown"]):
        set_reading(i, value)

    # Exercise the real time trigger callback without waiting for the clock.
    async def on_time(event):
        await run(local, event)

    with patch.object(time_trigger, "async_track_time_change") as clock:
        detach = await time_trigger.async_attach_trigger(
            hass, trigger, on_time, {"trigger_data": {"id": trigger["id"], "idx": "0"}}
        )
        clock.assert_called_once()
        assert clock.call_args.kwargs == {"hour": 19, "minute": 0, "second": 0}
        clock.call_args.args[1](datetime(2026, 1, 1, 19, tzinfo=timezone.utc))
        await hass.async_block_till_done()
        detach()
    assert calls == ["create"] and extra == []
    assert "Low (1)" in notices[NOTICE]["message"] and IDS[1] in notices[NOTICE]["message"]
    assert IDS[2] in notices[NOTICE]["message"] and IDS[0] not in notices[NOTICE]["message"]

    for event in ({"trigger": {"platform": None}}, {"trigger": {"id": "other"}}):
        await run(alert, event)
        assert not calls and not extra

    # Readings are strings as they would be in the state machine.
    samples = {"0": "low", "14.9": "low", "15": "low", "15.1": "ok", "100": "ok",
               "-1": "invalid", "101": "invalid", "unknown": "invalid", "unavailable": "invalid",
               "NaN": "invalid", "inf": "invalid", "bad": "invalid"}
    for n, values in enumerate(product(samples, repeat=3), 1):
        for i, value in enumerate(values):
            set_reading(i, value)
        await run(alert)
        low = [key for key, v in zip(IDS, values) if samples[v] == "low"]
        invalid = [key for key, v in zip(IDS, values) if samples[v] == "invalid"]
        assert extra == ([fixed] if low else []), (values, extra)
        if low or invalid:
            assert calls == ["create"] and len(notices) == 1
            message = notices[NOTICE]["message"]
            assert f"Low ({len(low)})" in message and f"invalid ({len(invalid)})" in message
            assert message.splitlines()[1] == (", ".join(low) or "—")
            assert message.splitlines()[-1] == (", ".join(invalid) or "—")
        else:
            assert calls == ["dismiss"] and not notices

    set_reading(0, "50")
    set_reading(1, "2", {"device_class": "battery", "unit_of_measurement": "V"})
    set_reading(2, "3", {"device_class": "humidity", "unit_of_measurement": "%"})
    await run(alert)
    assert "invalid (2)" in notices[NOTICE]["message"] and not extra
    hass.states.async_remove(IDS[1])
    set_reading(2, "5")
    await run(alert)
    assert "invalid (1)" in notices[NOTICE]["message"] and extra == [fixed]
    await run(alert, group="automation.other")
    assert len(notices) == 2
    set_reading(1, "60")
    set_reading(2, "60")
    await run(alert)
    assert list(notices) == ["battery_digest_automation_other"] and not extra
    print(f"Passed {n} reading combinations, clock, manual runs, metadata and group isolation.")


async def main():
    with TemporaryDirectory() as empty:
        hass = HomeAssistant(empty)
        try:
            await exercise(hass)
        finally:
            hass.import_executor.shutdown(wait=True)


if __name__ == "__main__":
    asyncio.run(main())
