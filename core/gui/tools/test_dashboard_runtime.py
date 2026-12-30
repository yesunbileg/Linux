"""Offline checks of actual dashboard QML JS bodies; no desktop/commands."""

import re
import shutil
import subprocess
from pathlib import Path

import pytest

QML = Path(__file__).resolve().parents[1] / "qml/yesko"


def function(file, name):
    source = (QML / file).read_text()
    match = re.search(
        rf"^    function {name}\((.*?)\)(?:: \w+)? \{{(.*?)^    \}}",
        source,
        re.MULTILINE | re.DOTALL,
    )
    assert match is not None, name
    params = re.sub(r": (?:string|int|var|bool)\b", "", match[1])
    return f"function {name}({params}) {{{match[2]}}}"


def run_node(script):
    node = shutil.which("node")
    if node is None:
        pytest.skip("Node.js not installed")
    result = subprocess.run(
        [node, "-"],
        check=False,
        input=script,
        text=True,
        capture_output=True,
        timeout=10,
    )
    assert result.returncode == 0, result.stderr


def test_close_toggle_and_explicit_background():
    run_node(
        "\n".join(
            function("WindowFactory.qml", key)
            for key in ("close", "hideForTask", "toggle")
        )
        + """
        const assert = require('node:assert/strict');
        let reopenOnFinish = false;
        let prompted = 0, destroyed = 0, opened = 0;
        const backend = {busy: true, authVisible: true, confirmationVisible: false};
        const window = {requestClose() { prompted++; }, destroy() { destroyed++; }};
        let activeWindow = window;
        function open() { opened++; }
        function closeNow() { destroyed++; activeWindow = null; }
        toggle();
        close();
        assert.equal(prompted, 2);
        assert.equal(destroyed, 0);
        hideForTask();
        assert.equal(destroyed, 0);
        assert.equal(reopenOnFinish, false);
        backend.authVisible = false;
        hideForTask();
        assert.equal(destroyed, 1);
        assert.equal(reopenOnFinish, true);
        toggle();
        assert.equal(opened, 1);
        """
    )


def test_terminal_result_validates_object_types_and_request_correlation():
    run_node(
        "\n".join(function("Backend.qml", key) for key in ("parse", "terminalResult"))
        + """
        const assert = require('node:assert/strict');
        const root = {operationModule: 'network'};
        for (const raw of ['null', 'true', '7', '"echo"', '[]', '{', '{}',
                           '{"requestId":7,"ok":"true"}', '{"requestId":"7","ok":true}']) {
            const result = terminalResult(raw, 0, 7);
            assert.equal(result.ok, false, raw);
            assert.equal(result.state, 'error', raw);
            assert.equal(result.requestId, 7, raw);
        }
        const reply = JSON.stringify({requestId:7, ok:true, state:'success'});
        assert.equal(terminalResult(reply, 0, 7).ok, true);
        assert.equal(terminalResult(reply, 1, 7).ok, false);
        assert.equal(terminalResult(reply, 0, 8, true), null);
        assert.equal(terminalResult(reply, 0, 8).requestId, 8);
        assert.equal(terminalResult(reply, 0, 8).ok, false);
        """
    )


def test_owning_action_settles_for_failed_start_and_malformed_output():
    keys = ("parse", "terminalResult", "failedToStart", "exitCode", "settleAction")
    run_node(
        "\n".join(function("Backend.qml", key) for key in keys)
        + """
        const assert = require('node:assert/strict');
        let operationModule = 'network', operationRequestId = 18;
        let busy = true, lastResult, output, taskState, settled = 0, refreshed = [];
        function finish() { busy = false; settled++; }
        function refreshStatus(module) { refreshed.push(module); }
        const process = {running: true, awaitingStart: true};
        assert.equal(failedToStart(process), false);
        process.running = false;
        if (failedToStart(process)) settleAction('', '', -1);
        assert.equal(busy, false);
        assert.equal(settled, 1);
        assert.equal(lastResult.requestId, 18);
        assert.equal(taskState, 'error');
        assert.equal(failedToStart(process), false);
        busy = true;
        settleAction('null', '', 0);
        assert.equal(busy, false);
        assert.equal(settled, 2);
        assert.equal(lastResult.requestId, 18);
        assert.equal(taskState, 'error');
        assert.deepEqual(refreshed, ['network','network']);
        busy = true;
        settleAction('{"ok":true,"state":"success","requestId":18}', '', exitCode(0, 1));
        assert.equal(busy, false);
        assert.equal(taskState, 'error');
        """
    )


def test_pending_close_dialog_cancels_close_on_escape_not_background():
    center = QML / "ControlCenter.qml"
    dialog = (QML / "components/CloseTaskDialog.qml").read_text()
    assert "Keys.onEscapePressed: root.back()" in dialog
    assert "onBack: root.closeConfirmVisible = false" in center.read_text()
    run_node(
        function("ControlCenter.qml", "requestClose")
        + """
        const assert = require('node:assert/strict');
        let closed = 0;
        const root = {closeConfirmVisible: false, close() { closed++; },
                      backend: {busy: true, authVisible: false, confirmationVisible: false}};
        requestClose();
        assert.equal(root.closeConfirmVisible, true);
        assert.equal(closed, 0);
        root.closeConfirmVisible = false;
        root.backend.busy = false;
        root.backend.authVisible = true;
        requestClose();
        assert.equal(root.closeConfirmVisible, true);
        assert.equal(closed, 0);
        root.closeConfirmVisible = false;
        root.backend.authVisible = false;
        requestClose();
        assert.equal(closed, 1);
        """
    )


def test_snapshot_keeps_degraded_module_details_and_keeps_old_data_on_bad_output():
    keys = ("parse", "terminalResult", "settleSnapshot")
    run_node(
        "\n".join(function("Backend.qml", key) for key in keys)
        + """
        const assert = require('node:assert/strict');
        let snapshotRequestId = 9, lastResult, taskState, snapshotData, statusByModule, settled = 0;
        function finish() { settled++; }
        const warnings = {requestId: 9, ok: false, state: 'error', modules: {battery: {health: 'fail'}}};
        settleSnapshot(JSON.stringify(warnings), 1);
        assert.deepEqual(snapshotData, warnings);
        settleSnapshot('null', 0);
        assert.deepEqual(snapshotData, warnings);
        assert.equal(lastResult.requestId, 9);
        assert.equal(taskState, 'error');
        assert.equal(settled, 2);
        """
    )
