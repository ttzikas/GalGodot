extends SceneTree
## Two-process LIVE LAN WebSocket test for protocol v2 (real sockets, real envelopes).
## Host:  godot --headless --path . -s res://tests/test_lan_live.gd -- --role=host
## Client: godot --headless --path . -s res://tests/test_lan_live.gd -- --role=client --code=XXXX-XXXX
## (tools/run_live_lan_test.sh orchestrates both; loopback code FW00-0082 on one box.)
##
## Verified over real sockets:
##   HELLO_JOIN -> WELCOME(peer_token) -> STATE_SNAPSHOT_PLAYER (no GM keys, hidden entity absent)
##   INTENT_ROLL (GM RNG) -> public ROLL_TOAST -> SET_READY
##   GM hidden roll -> client gets ROLL_TOAST {gm_hidden, total:null, no rolls/breakdown}
##   GM pause -> COMBAT_SYNC; client INTENT_ROLL while paused is REJECTED server-side

const PacketPolicy = preload("res://networking/packet_policy.gd")

var net = null
var role_arg := "host"
var code_arg := ""
var done := false
var phase := 0 # client: 0 wait welcome, 1 roll sent, 2 ready sent, 3 wait hidden toast + pause
var got_toast := false
var got_hidden := false
var rolls_before := 0


func _initialize() -> void:
    _boot.call_deferred()


func _boot() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--role="):
            role_arg = arg.trim_prefix("--role=")
        elif arg.begins_with("--code="):
            code_arg = arg.trim_prefix("--code=")

    net = root.get_node_or_null("NetSession")
    if net == null:
        net = load("res://networking/net_session.gd").new()
        net.name = "NetSession"
        root.add_child(net)

    net.lobby_changed.connect(_on_lobby_changed)
    net.roll_toast.connect(_on_roll_toast)
    net.chronicle_changed.connect(func(_e): _on_lobby_changed([], {}))
    net.room_closed.connect(func(msg): print("ROOM_CLOSED: ", msg))

    create_timer(26.0).timeout.connect(func():
        if not done:
            done = true
            print("LAN_TEST_TIMEOUT phase=", phase, " got_toast=", got_toast, " got_hidden=", got_hidden)
            quit(9)
    )

    if role_arg == "host":
        var err = net.host_room("SandboxGM", "Live LAN Test Table", 7777)
        if err != OK:
            print("HOST_FAILED err=", err)
            quit(2)
            return
        print("LAN_HOST_SHORT=", net.short_code)
        print("LAN_HOST_CODE=", net.room_code)
    else:
        await create_timer(0.6).timeout
        var err = net.join_room(code_arg, "PlayerBryn", "")
        if err != OK:
            print("JOIN_FAILED err=", err)
            quit(3)


func _count_public_rolls() -> int:
    var n := 0
    for c in (net.campaign_state.get("chronicle_entries", []) as Array):
        if c is Dictionary and str(c.get("audience", "")) == "all" and str(c.get("channel", "")) == "rolls":
            n += 1
    return n


func _on_roll_toast(toast: Dictionary) -> void:
    if role_arg != "client" or done:
        return
    var kind := str(toast.get("kind", ""))
    if kind == "public" and toast.get("total") != null:
        got_toast = true
        print("LAN_CLIENT_TOAST public roll total=", toast.get("total"))
    elif kind == "gm_hidden":
        got_hidden = toast.get("total") == null and toast.get("rolls_shown") == null \
            and toast.get("breakdown") == null and toast.get("expr_public") == null
        print("LAN_CLIENT_HIDDEN_TOAST display='", toast.get("display"), "' leaks_nothing=", got_hidden)
    _on_lobby_changed([], {})


func _on_lobby_changed(_seats: Array, _info: Dictionary) -> void:
    if done or net == null:
        return
    if role_arg == "host":
        for s in (net.campaign_state.get("seats", []) as Array):
            if s is Dictionary and str(s.get("player_name", "")) == "PlayerBryn" and bool(s.get("ready", false)):
                var chron_ok := false
                for c in (net.campaign_state.get("chronicle_entries", []) as Array):
                    if c is Dictionary and str(c.get("audience", "")) == "all" and str(c.get("channel", "")) == "rolls":
                        chron_ok = true
                var dm_still_local: bool = str(net.campaign_state.get("dm_notes_global", "")).begins_with("GM fixture")
                var hidden_present: bool = false
                for e in (net.campaign_state.get("entities", []) as Array):
                    if e is Dictionary and str(e.get("visibility", "")) == "hidden":
                        hidden_present = true
                done = true
                # Hidden roll (full value stays gm_only), then pause the room.
                net.gm_hidden_roll("live hidden check", "1d20+4")
                var gm_only_roll := false
                for c in (net.campaign_state.get("chronicle_entries", []) as Array):
                    if c is Dictionary and str(c.get("audience", "")) == "gm_only" and str(c.get("channel", "")) == "rolls" and typeof((c.get("payload", {}) as Dictionary).get("total")) == TYPE_INT:
                        gm_only_roll = true
                net.set_paused(true)
                rolls_before = _count_public_rolls()
                print("GM_HOST_VERIFIED chronicle_has_public_roll=", chron_ok, " dm_notes_local=", dm_still_local, " hidden_entity_local=", hidden_present, " gm_only_roll_logged=", gm_only_roll, " seq=", net._seq)
                create_timer(1.8).timeout.connect(func():
                    var rejected := false
                    for l in net.audit_lines:
                        if str(l).find("while room is paused") >= 0:
                            rejected = true
                    var unchanged := _count_public_rolls() == rolls_before
                    print("GM_PAUSE_ENFORCED=", rejected and unchanged, " (intent_logged_rejected=", rejected, " public_rolls_unchanged=", unchanged, ")")
                    net.leave_room(true)
                    quit(0 if (chron_ok and dm_still_local and hidden_present and gm_only_roll and rejected and unchanged) else 5)
                )
                return
    else:
        if net.player_snapshot.is_empty():
            return
        var clean := PacketPolicy.assert_clean_for_player(net.player_snapshot)
        var no_gm_only: bool = PacketPolicy.find_forbidden_keys(net.player_snapshot).is_empty()
        var hidden_absent := true
        for e in (net.player_snapshot.get("entities", []) as Array):
            if e is Dictionary and str(e.get("entity_id", "")) == "ent_goblin_1":
                hidden_absent = false
        if not clean or not no_gm_only or not hidden_absent:
            done = true
            print("SECRECY_BREACH_ON_CLIENT clean=", clean, " no_gm_only=", no_gm_only, " hidden_absent=", hidden_absent)
            quit(7)
            return
        if phase == 0 and str(net.my_peer_token) != "":
            phase = 1
            print("LAN_CLIENT_WELCOME seats=", (net.player_snapshot.get("seats", []) as Array).size(), " entities=", (net.player_snapshot.get("entities", []) as Array).size(), " token_len=", str(net.my_peer_token).length())
            net.player_roll_intent("1d20", "live test roll")
            return
        if phase == 1 and got_toast:
            phase = 2
            net.set_my_ready(true)
            return
        if phase == 2:
            for s in (net.player_snapshot.get("seats", []) as Array):
                if s is Dictionary and str(s.get("player_name", "")) == "PlayerBryn" and bool(s.get("ready", false)):
                    phase = 3
                    print("LAN_CLIENT_READY_CONFIRMED; waiting for hidden toast + pause")
                    return
        if phase == 3 and got_hidden and net.paused:
            phase = 4
            print("LAN_CLIENT_PAUSED_AND_HIDDEN_OK — now sending INTENT_ROLL while paused (must be rejected)")
            net.player_roll_intent("1d20", "should be rejected while paused")
            create_timer(0.9).timeout.connect(func():
                done = true
                print("LAN_CLIENT_VERIFIED envelope roundtrip + hidden toast leaks nothing + paused intent sent; 0 secret keys on client")
                net.leave_room(true)
                quit(0)
            )
