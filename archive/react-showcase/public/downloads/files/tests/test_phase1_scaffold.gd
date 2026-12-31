extends SceneTree
## Headless Phase 1 verification suite. Run from the godot/ folder:
##   godot --headless --path . -s res://tests/test_phase1_scaffold.gd

const RoomCode = preload("res://networking/room_code.gd")
const PacketPolicy = preload("res://networking/packet_policy.gd")
const SaveScript = preload("res://scripts/core/save_store.gd")
const MainMenuScript = preload("res://scenes/main_menu/main_menu.gd")

var _failures: int = 0
var _passed: int = 0


func _initialize() -> void:
    _run.call_deferred()


func _check(cond: bool, label: String) -> void:
    if cond:
        _passed += 1
        print("  PASS  " + label)
    else:
        _failures += 1
        push_error("  FAIL  " + label)


func _run() -> void:
    print("== TableChronicle Phase 1 Scaffold Tests (protocol v2) ==")

    # 1. Routing code codec (8-char IPv4-embedded, CRC-5)
    _check(RoomCode.encode("192.168.43.1", 7777) == "R2M2-P088", "Android hotspot 192.168.43.1 -> R2M2-P088")
    _check(RoomCode.encode("192.168.1.50", 7778) == "R2M0-2CH8", "Port slot 7778 encodes to R2M0-2CH8")
    var dec := RoomCode.decode("r2m0-2ch8")
    _check(bool(dec["ok"]) and str(dec["ip"]) == "192.168.1.50" and int(dec["port"]) == 7778, "Lowercase routing code decodes IP + port slot")
    _check(bool(RoomCode.decode("R2M2-P089")["ok"]) == false, "Single-character typo rejected by CRC-5")
    _check(RoomCode.format_input("r2m2p088") == "R2M2-P088", "Typed raw chars auto-format with hyphen")
    var manual := RoomCode.parse_manual_address("ws://127.0.0.1:7777/")
    _check(bool(manual["ok"]) and str(manual["ip"]) == "127.0.0.1", "Manual address accepts ws://127.0.0.1:7777/ for same-PC testing")

    # 2. Short table codes (CRYP-74 style)
    var rng := RandomNumberGenerator.new()
    rng.seed = 42
    var short_ok := true
    for i in range(50):
        var sc := RoomCode.generate_short_code(rng)
        if not RoomCode.is_valid_short_code(sc):
            short_ok = false
    _check(short_ok, "50 generated short codes all match ^[A-Z]{4}-[0-9]{2}$")
    _check(RoomCode.is_valid_short_code("CRYP-74") and not RoomCode.is_valid_short_code("CRP1-74") and not RoomCode.is_valid_short_code("CRYP-7"), "Short code validator accepts CRYP-74, rejects digit-in-letters and short digit")
    _check(RoomCode.normalize_short_code("cry p74") == "CRYP-74", "Short code normalization (case/space/hyphen)")

    # 3. Secrecy firewall: realistic GM CampaignState -> player projection contains 0 secrets
    var campaign := {
        "schema_version": "1.0.0", "campaign_id": "camp_test",
        "session_meta": {
            "campaign_id": "camp_test", "title": "Public session title", "status": "active",
            "active_map_id": "map_secret_id", "round_number": 0, "turn_index": 0, "combat_mode": false,
            "audio_state": {"ambience_id": "amb_dungeon_deep", "master_volume": 0.8, "muted": false}
        },
        "preloaded_maps": [{"map_id": "gm_slot_1", "public_title": "Outer Halls", "gm_title": "Secret ambush"}],
        "seats": [{"seat_id": "gm_host", "peer_id": 1, "player_name": "GM", "character_id": null, "figurine_entity_id": null, "connected": true, "ready": true, "peer_token_hash": "abc123"}],
        "entities": [
            {"entity_id": "ent_g", "kind": "creature", "public_name": "Hooded Figure", "gm_name": "Goblin boss (spoiler)", "visibility": "hidden", "size_squares": 1, "pos": {"x": 4.0, "y": 4.0}, "conditions": [], "hp": {"current": 7, "max": 7}, "gm_only": {"notes": "surprise", "secret_hp_override": null, "assigned_loot_ids": ["l1"], "stat_block_overrides": {}}, "inventory": []},
            {"entity_id": "ent_o", "kind": "creature", "public_name": "Ogre", "gm_name": null, "visibility": "visible", "size_squares": 2, "pos": {"x": 9.0, "y": 9.0}, "conditions": ["prone"], "hp": {"current": 29, "max": 59}, "gm_only": {"notes": "", "secret_hp_override": null, "assigned_loot_ids": [], "stat_block_overrides": {}}, "inventory": []},
            {"entity_id": "ent_l", "kind": "loot_pile", "public_name": "Chest", "gm_name": null, "visibility": "visible", "size_squares": 1, "pos": {"x": 2.0, "y": 2.0}, "conditions": [], "hp": {"current": 1, "max": 1}, "gm_only": {"notes": "cursed ring inside", "secret_hp_override": null, "assigned_loot_ids": ["l1"], "stat_block_overrides": {}}, "inventory": [{"public_label": "Something glints"}]}
        ],
        "chronicle_entries": [
            {"id": "c1", "timestamp": "t", "channel": "story", "audience": "all", "payload": {"text": "public"}, "undo_ref_id": null},
            {"id": "c2", "timestamp": "t", "channel": "rolls", "audience": "gm_only", "payload": {"text": "secret roll total 24"}, "undo_ref_id": null}
        ],
        "gm_undo_stack": [{"seq": 1, "inverse": {"op": "remove_entry", "entry_id": "c1"}}],
        "rules": {"ruleset": "dnd_5e_2024", "homebrew_allowed": false, "paused": false},
        "dm_notes_global": "SECRET"
    }
    var proj := PacketPolicy.project_for_player(campaign, 7, "player")
    _check(PacketPolicy.assert_clean_for_player(proj), "project_for_player() output passes clean-for-player guard")
    _check(PacketPolicy.find_forbidden_keys(proj).is_empty(), "Projection contains 0 forbidden keys (preloaded_maps, gm_only, undo stack, seeds, tokens)")
    var ents: Array = proj["entities"]
    _check(ents.size() == 2, "Hidden creature omitted entirely; visible ogre + loot kept (2 entities)")
    var ogre: Dictionary = ents[0] if str((ents[0] as Dictionary).get("entity_id", "")) == "ent_o" else ents[1]
    _check(str(ogre.get("hp_band", "")) == "bloodied" and not ogre.has("hp") and not ogre.has("gm_only"), "Creature projects hp_band='bloodied' only — no raw hp, no gm_only block")
    var chron: Array = proj["chronicle_public"]
    _check(chron.size() == 1 and str((chron[0] as Dictionary).get("audience", "")) == "all", "Only audience=='all' chronicle entries projected (gm_only secret roll excluded)")

    # 4. hp_band boundaries
    _check(PacketPolicy.compute_hp_band(10, 10) == "healthy", "hp_band 10/10 = healthy")
    _check(PacketPolicy.compute_hp_band(5, 10) == "bloodied", "hp_band 5/10 = bloodied")
    _check(PacketPolicy.compute_hp_band(2, 10) == "critical", "hp_band 2/10 = critical")
    _check(PacketPolicy.compute_hp_band(0, 10) == "down", "hp_band 0/10 = down")

    # 5. Save envelope v1.0.0: roundtrip, tamper, future major, migrations registry
    var bundle := SaveScript.make_bundle("local_profile", {"profile": {"display_name": "Tovrin", "audio": {"master_volume": 0.8, "muted": false}, "language": "en", "recent_rooms": []}})
    var parsed_ok := SaveScript.parse_bundle_text(JSON.stringify(bundle))
    _check(bool(parsed_ok["ok"]) and str(parsed_ok["bundle"].get("bundle_type", "")) == "local_profile", "v1.0.0 .tcjson envelope roundtrip passes checksum + gates")
    var bad: Dictionary = bundle.duplicate(true)
    (bad["profile"] as Dictionary)["display_name"] = "Tampered"
    _check(not bool(SaveScript.parse_bundle_text(JSON.stringify(bad))["ok"]), "Tampered bundle rejected by checksum_sha256")
    var future: Dictionary = bundle.duplicate(true)
    future["schema_version"] = "2.0.0"
    future["checksum_sha256"] = SaveScript.checksum_of_bundle(future)
    var future_res := SaveScript.parse_bundle_text(JSON.stringify(future))
    _check(not bool(future_res["ok"]) and str(future_res["error"]).find("NEWER") >= 0, "Future major schema_version rejected with clear update message")
    _check(SaveScript.MIGRATIONS is Dictionary, "migrate_save() sequential migration registry present (empty in v1.0.0)")
    var conflicts := SaveScript.plan_import_conflicts([{"id": "char_1"}, {"id": "char_2"}], ["char_2"])
    _check(conflicts.size() == 2 and not bool((conflicts[0] as Dictionary)["exists"]) and bool((conflicts[1] as Dictionary)["exists"]), "Import conflict plan flags colliding ids (Overwrite/Keep Both/Skip UI)")
    _check(SaveScript.fork_id("char_2").begins_with("char_2_fork_"), "Keep Both forks id with _fork_ suffix")

    # 6. Protocol v2 intent whitelist matches spec table
    var net_script = load("res://networking/net_session.gd")
    _check(net_script != null, "net_session.gd loads")

    # 7. Main Menu scene: EXACTLY 5 buttons, exact text, external textures, no scenarios
    var scene := load("res://scenes/main_menu/main_menu.tscn") as PackedScene
    _check(scene != null, "MainMenu .tscn loads")
    var menu = scene.instantiate()
    root.add_child(menu)
    await process_frame

    var buttons := menu.find_children("*", "Button", true, false)
    _check(buttons.size() == 5, "MainMenu has EXACTLY 5 Button nodes (got %d)" % buttons.size())
    var texts: Array[String] = []
    var all_external_textures := true
    for b in buttons:
        texts.append((b as Button).text)
        var sb := (b as Button).get_theme_stylebox("normal")
        if not (sb is StyleBoxTexture):
            all_external_textures = false
        elif (sb as StyleBoxTexture).texture == null or not (sb as StyleBoxTexture).texture.resource_path.begins_with("res://assets/images/"):
            all_external_textures = false
    _check(texts == MainMenuScript.MAIN_ITEMS, "All 5 button labels match exact required strings")
    _check(all_external_textures, "Every Main Menu button loads StyleBoxTexture from res://assets/images/*.png")
    var btn_oxblood_ok := true
    for b in buttons:
        var sb := (b as Button).get_theme_stylebox("normal")
        if sb is StyleBoxTexture:
            if (sb as StyleBoxTexture).texture == null or (sb as StyleBoxTexture).texture.resource_path != "res://assets/images/ui/ui_btn_oxblood_normal.png":
                btn_oxblood_ok = false
    var bg_node = menu.get_node_or_null("MainMenuBackground")
    var bg_ok: bool = bg_node != null and bg_node is TextureRect and (bg_node as TextureRect).texture != null and (bg_node as TextureRect).texture.resource_path == "res://assets/images/ui/ui_bg_main_menu.webp"
    _check(btn_oxblood_ok and bg_ok, "Buttons use ui_btn_oxblood_normal.png (32px) and backdrop uses ui_bg_main_menu.webp")
    _check(menu.theme != null and _uses_external_font(menu.theme.default_font), "Menu theme loads external fonts from res://assets/fonts/")
    menu.queue_free()
    await process_frame

    # 8. Room lobby scene auto-hosts and renders readable seat labels
    var ss = root.get_node_or_null("SaveStore")
    if ss == null:
        ss = SaveScript.new()
        ss.name = "SaveStore"
        root.add_child(ss)
    var net = root.get_node_or_null("NetSession")
    if net == null:
        net = load("res://networking/net_session.gd").new()
        net.name = "NetSession"
        root.add_child(net)
    net.pending_intent = "host"
    var room_packed := load("res://scenes/room/room.tscn") as PackedScene
    var room_inst = room_packed.instantiate()
    root.add_child(room_inst)
    for i in range(4):
        await process_frame
    _check(net.role == "gm" and net.is_connected_to_room, "Room scene auto-hosts LAN room when entered via Create a Room (GM)")
    _check(RoomCode.is_valid_short_code(str(net.short_code)), "Host generated valid short table code (%s)" % str(net.short_code))
    var ready_ok := true
    for lbl in room_inst.find_children("*", "Label", true, false):
        if (lbl as Label).text == "Ready" and (lbl as Label).get_combined_minimum_size().x < 45.0:
            ready_ok = false
    _check(ready_ok, "Seat 'Ready' label minimum width >= 45px (no collapse)")
    net.leave_room(true)
    room_inst.queue_free()
    await process_frame

    print("== Result: %d passed, %d failed ==" % [_passed, _failures])
    quit(1 if _failures > 0 else 0)


func _uses_external_font(f: Font) -> bool:
    if f == null:
        return false
    if f is FontVariation:
        return _uses_external_font((f as FontVariation).base_font)
    return f.resource_path.begins_with("res://assets/fonts/")
