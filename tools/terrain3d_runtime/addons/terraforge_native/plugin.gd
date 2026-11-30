@tool
extends EditorPlugin
## Mobile-first editor controls: only a tiny button remains in the 3D toolbar.
## Settings appear in a dismissible popup rather than a permanent bottom panel.
const Brush = preload("res://addons/terraforge_native/native_brush.gd")
var _brush := Brush.new()
const StrokeSampler = preload("res://addons/terraforge_native/native_stroke_sampler.gd")
const PaintFootprint = preload("res://addons/terraforge_native/paint_footprint.gd")
const PaintControl = preload("res://addons/terraforge_native/control_paint.gd")
const AutoPaint = preload("res://addons/terraforge_native/auto_slope_paint.gd")
var _auto_rules_at_press: Array[Dictionary]=[]
var _auto_preserve_at_press:=true
const PaintHistory = preload("res://addons/terraforge_native/paint_stroke_history.gd")
var _paint_history:=PaintHistory.new()
var _paint_slot: int=-1
var _paint_slot_at_press: int=-1
var _paint_dabs:=0
var _paint_stopped:=false
var _stroke_sampler := StrokeSampler.new()
var _basic_accepting := false
var _basic_dabs := 0
var _basic_max_us := 0
var _basic_chained_dispatches := 0
var _basic_live_discarded := 0
var _basic_live_sweeps := 0
const BASIC_CHAIN_BUDGET_US := 2500
var _basic_error := ""

var _toolbar: HBoxContainer
var _menu_button: Button
var _brush_button: CheckButton
var _popup: PopupPanel
var _material_popup: PopupPanel
var _material_browser: VBoxContainer
var _sculpt_radius:=8.0
var _paint_radius:=2.0
var _material_reload_settings:=true
var _paint_inspector: EditorInspectorPlugin
var _source_inspector: EditorInspectorPlugin
var _preview_camera_overrides: Dictionary={}
var _status: Label
var _stats_label: Label
var _tool_select: OptionButton
var _tool_help: Label
var _radius: HSlider
var _strength: HSlider
var _profile_select: OptionButton
var _layer_row: HBoxContainer
var _layer_enable: Button
var _layer_select: OptionButton
var _layer_add: Button
var _layer_visible: CheckButton
var _layer_restore: Button
var _advanced_row: HBoxContainer
var _advanced_label: Label
var _stamp_preset: OptionButton
var _stamp_at_press := 0
var _stamp_angle: SpinBox
var _stamp_angle_at_press := 0.0
var _smooth_mode: OptionButton
var _smooth_mode_at_press := 0
var _weather_mode: OptionButton
var _weather_mode_at_press := 0
var _ramp_rise: SpinBox
var _ramp_rise_at_press := 5.0
var _ramp_profile: OptionButton
var _ramp_profile_at_press := 0
var _ramp_curve: CheckButton
var _ramp_curve_at_press := false
var _current_tool: int = 0
var _ramp_setting: float = 5.0
var _weather_setting: float = 3.0
var _radius_display: Label
var _strength_display: Label
var _active: Node3D
var _stroke_active: bool = false
var _touch_session: bool = false
var _last_touch_ms: int = -100000
var _last_stats_update_ms: int = -100000
var _input_count := 0
var _hit_count := 0
var _changed_count := 0
var _last_input_result := "Brush OFF"
var _raw_status := ""
var _drop_button: Button
var _drop_active := false
var _drop_started := 0
var _drop_previous_frame := 0
var _drop_rows: Array = []
var _drop_meta: Dictionary = {}
var _drop_ray_count := 0
var _drop_ray_us := 0
var _drop_ray_max_us := 0
var _drop_input_us := 0
var _drop_input_count := 0
var _drop_pump_us := 0
var _drop_dispatch_us := 0
var _drop_poll_us := 0
var _drop_sync_us := 0
var _drop_taken_age_us := 0
var _drop_canceled := 0
var _drop_follow_age_us := 0
var _drop_follow_error_m := -1.0
var _drop_follow_commits := 0
var _drop_advanced_us := 0
var _drop_status_us := 0
const DROP_LIMIT := 3600
const DROP_COLUMNS := ["t_us","frame_interval_us","plugin_process_us","input_count","input_us","ray_count","ray_us","ray_max_us","pump_us","advanced_poll_us","status_us","native_write_count","native_write_us","publish_cpu_us","layer_bytes_est","changed_samples","history_merge_us","tool","radius_m","stroke_active","worker_busy","brush_enabled","pending_dabs","draw_calls","render_objects","physics_process_s","dispatch_us","poll_us","sync_dab_us","queue_oldest_age_us","queue_taken_age_us","canceled_dabs","native_validate_us","native_pixel_us","worker_poll_join_us","snapshot_verify_us","commit_us","worker_compute_us","follow_offer_to_commit_us_max","follow_world_error_m_max","follow_commits"]
var _touch_index := -1
var _multi_touch := false
var _corridor_points: Array[Vector2] = []
var _corridor_error := ""
var _corridor_length := 0.0
var _corridor_tool := -1
var _corridor_radius := 0.0
var _corridor_power := 0.0

func _enter_tree() -> void:
    # Forward viewport events even when the native node is locked/deselected.
    # The handler still passes all events through when Brush is off.
    set_input_event_forwarding_always_enabled()
    _toolbar = HBoxContainer.new()
    _toolbar.name = "TerraForgeQuickTools"
    _toolbar.add_theme_constant_override("separation", 3)
    _menu_button = Button.new()
    _menu_button.text = "Arazi"
    _menu_button.tooltip_text = "TerraForge araçları ve ayarları"
    _menu_button.pressed.connect(_toggle_popup)
    _toolbar.add_child(_menu_button)
    _brush_button = CheckButton.new()
    _brush_button.text = "Fırça"
    _brush_button.tooltip_text = "Araziyi şekillendirmek için aç; kamerayı hareket ettirmek için kapat."
    _brush_button.toggled.connect(_toggle_brush)
    _toolbar.add_child(_brush_button)
    var quick_materials:=Button.new()
    quick_materials.text="Doku"
    quick_materials.tooltip_text="Materyal stüdyosunu aç"
    quick_materials.pressed.connect(_show_material_browser)
    _toolbar.add_child(quick_materials)
    # Godot's supported 3D toolbar container, NOT its large bottom panel.
    add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)

    _popup = PopupPanel.new()
    _popup.name = "TerraForgeTools"
    _toolbar.add_child(_popup)
    var content: VBoxContainer = VBoxContainer.new()
    content.custom_minimum_size = Vector2(290, 0)
    content.add_theme_constant_override("separation", 7)
    var tool_scroll:=ScrollContainer.new()
    tool_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    _popup.add_child(tool_scroll)
    content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    tool_scroll.add_child(content)

    var header: HBoxContainer = HBoxContainer.new()
    content.add_child(header)
    var title: Label = Label.new()
    title.text = "TERRAFORGE"
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    header.add_child(title)
    var new_button: Button = Button.new()
    new_button.text = "+ Yeni"
    new_button.tooltip_text = "Düzenlenebilir boş arazi oluştur."
    new_button.pressed.connect(_choose_new_size)
    header.add_child(new_button)
    var save_button: Button = Button.new()
    save_button.text = "Kaydet"
    save_button.pressed.connect(_save_active)
    header.add_child(save_button)
    var materials_button:=Button.new()
    materials_button.text="Materyal"
    materials_button.pressed.connect(_show_material_browser)
    header.add_child(materials_button)
    var close_tools:=Button.new()
    close_tools.text="Kapat"
    close_tools.pressed.connect(_popup.hide)
    header.add_child(close_tools)
    _material_popup=PopupPanel.new()
    _material_popup.name="TerraForgeMaterialLibrary"
    _toolbar.add_child(_material_popup)
    _material_browser=preload("res://addons/terraforge_native/material_browser.gd").new()
    var material_margin:=MarginContainer.new()
    for edge: String in ["margin_left","margin_top","margin_right","margin_bottom"]:
        material_margin.add_theme_constant_override(edge,10)
    # A plain bounded root prevents a scroll page minimum from inflating the popup.
    var material_root:=Control.new()
    material_root.clip_contents=true
    _material_popup.add_child(material_root)
    material_root.add_child(material_margin)
    material_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    material_margin.add_child(_material_browser)
    _material_browser.apply_requested.connect(_apply_material_preview)
    _material_browser.clear_requested.connect(_clear_material_preview)
    # Draft channel edits only affect isolated sphere.
    # Terrain triplanar changes only on explicit apply.
    _material_browser.paint_requested.connect(_start_material_paint)
    _material_browser.inspect_requested.connect(_inspect_material_asset)
    _material_browser.close_requested.connect(_material_popup.hide)
    _material_browser.selected_changed.connect(_sync_catalog_asset)
    _material_browser.slot_requested.connect(_select_loaded_material)
    _material_popup.popup_hide.connect(_material_browser.clear_preview)
    _paint_inspector=preload("res://addons/terraforge_native/paint_inspector.gd").new()
    _paint_inspector.owner_plugin=self
    add_inspector_plugin(_paint_inspector)
    _source_inspector=preload("res://addons/terraforge_native/source_inspector.gd").new()
    _source_inspector.owner_plugin=self
    add_inspector_plugin(_source_inspector)

    var tool_row: HBoxContainer = HBoxContainer.new()
    content.add_child(tool_row)
    var label: Label = Label.new()
    label.text = "Araç"
    tool_row.add_child(label)
    _tool_select = OptionButton.new()
    for tool_name in ["Yükselt", "Alçalt", "Yumuşat", "Düzleştir", "Dağ Sırtı", "Vadi", "Rampa", "Şekil Bas", "Aşındır", "Materyal Boya", "Kurallı Boya"]:
        _tool_select.add_item(tool_name)
    var tool_tips := ["Yüzeyi yükselt.", "Yüzeyi alçalt.", "Yükseklik geçişlerini yumuşat.", "Başlangıç yüksekliğine doğru düzleştir.", "Hat çiz; bırakınca dağ sırtı oluşur.", "Hat çiz; bırakınca vadi açılır.", "Başlangıçtan bitişe düz eğim; bırakınca uygula. En fazla 24 m uzunluk, 7 m yarıçap.", "Tek dokunuşla tepe, oyuk veya hendek; yarıçap en fazla 7 m.", "Yamaç veya su aşınması; dokun ve bırak.", "Materyali önizle, sonra arazide boya. Yarıçap en fazla 4 m. Bu araçta geri al/yinele boyama geçmişini kullanır.", "Materyal panelindeki eğim/yükseklik sınırlarına uyan hücreleri boya; en fazla 4 m yarıçap."]
    for i in range(tool_tips.size()):
        _tool_select.get_popup().set_item_tooltip(i,tool_tips[i])
    _tool_select.item_selected.connect(_on_tool_changed)
    _tool_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    tool_row.add_child(_tool_select)
    var undo_button: Button = Button.new()
    undo_button.text = "Geri al"
    undo_button.tooltip_text = "Son arazi işlemini geri al."
    undo_button.pressed.connect(_undo)
    tool_row.add_child(undo_button)
    var redo_button: Button = Button.new()
    redo_button.text = "Yinele"
    redo_button.tooltip_text = "Geri alınan işlemi yinele."
    redo_button.pressed.connect(_redo)
    tool_row.add_child(redo_button)
    _tool_help = Label.new()
    _tool_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _tool_help.add_theme_font_size_override("font_size",13)
    _tool_help.modulate.a=0.85
    _tool_help.text=tool_tips[0]
    content.add_child(_tool_help)

    var radius_row: HBoxContainer = HBoxContainer.new()
    content.add_child(radius_row)
    var radius_label: Label = Label.new()
    radius_label.text = "Yarıçap"
    radius_label.custom_minimum_size.x = 58
    radius_row.add_child(radius_label)
    _radius = HSlider.new()
    _radius.tooltip_text = "Fırçanın metre cinsinden yarıçapı."
    _radius.min_value = 1.0
    _radius.max_value = 36.0
    _radius.step = 0.5
    _radius.value = 8.0
    _radius.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    radius_row.add_child(_radius)
    _radius_display = Label.new()
    _radius_display.text = "8m"
    _radius_display.custom_minimum_size.x = 40
    radius_row.add_child(_radius_display)
    _radius.value_changed.connect(_radius_changed)

    var strength_row: HBoxContainer = HBoxContainer.new()
    content.add_child(strength_row)
    var strength_label: Label = Label.new()
    strength_label.text = "Güç"
    strength_label.custom_minimum_size.x = 58
    strength_row.add_child(strength_label)
    _strength = HSlider.new()
    _strength.tooltip_text = "Seçili aracın etki gücü."
    _strength.min_value = 0.25
    _strength.max_value = 12.0
    _strength.step = 0.25
    _strength.value = 3.0
    _strength.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    strength_row.add_child(_strength)
    _strength_display = Label.new()
    _strength_display.text = "3.0"
    _strength_display.custom_minimum_size.x = 40
    strength_row.add_child(_strength_display)
    _strength.value_changed.connect(_strength_changed)

    _advanced_row = HBoxContainer.new()
    _advanced_row.visible = false
    content.add_child(_advanced_row)
    _advanced_label = Label.new()
    _advanced_label.text = "Şekil"
    _advanced_label.custom_minimum_size.x = 58
    _advanced_row.add_child(_advanced_label)
    _stamp_preset = OptionButton.new()
    for preset_name in ["Tepe", "Oyuk", "Hendek", "Krater"]:
        _stamp_preset.add_item(preset_name)
    _stamp_preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _advanced_row.add_child(_stamp_preset)
    _stamp_angle=SpinBox.new()
    _stamp_angle.min_value=-180.0
    _stamp_angle.max_value=180.0
    _stamp_angle.step=15.0
    _stamp_angle.suffix="°"
    _stamp_angle.tooltip_text="Hendek yönü (dünya X eksenine göre)"
    _stamp_angle.visible=false
    _advanced_row.add_child(_stamp_angle)
    _stamp_preset.item_selected.connect(func(_index: int): _sync_stamp_angle())
    _ramp_rise = SpinBox.new()
    _ramp_rise.min_value = -40.0
    _ramp_rise.max_value = 40.0
    _ramp_rise.step = 0.5
    _ramp_rise.value = 5.0
    _ramp_rise.suffix = "m"
    _ramp_rise.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _advanced_row.add_child(_ramp_rise)
    _ramp_rise.visible = false
    _ramp_profile = OptionButton.new()
    for name in ["Düz eğim", "Yumuşak geçiş", "Dik geçiş", "Plato"]:
        _ramp_profile.add_item(name)
    _ramp_profile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _advanced_row.add_child(_ramp_profile)
    _ramp_profile.visible = false
    _ramp_curve = CheckButton.new()
    _ramp_curve.text = "Kavisli yol"
    _ramp_curve.tooltip_text = "Geniş dönüşlerle çiz; çakışan yollar reddedilir. Bırakınca uygula."
    content.add_child(_ramp_curve)
    _ramp_curve.visible = false
    _smooth_mode = OptionButton.new()
    _smooth_mode.add_item("Klasik",0)
    _smooth_mode.add_item("Geniş ölçek",1)
    _smooth_mode.add_item("İnce pürüz",2)
    _smooth_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _advanced_row.add_child(_smooth_mode)
    _smooth_mode.visible = false
    _smooth_mode.get_popup().set_item_tooltip(0,"Genel yüzey yumuşatma.")
    _smooth_mode.get_popup().set_item_tooltip(1,"Ana arazi şeklini yumuşatır, küçük ayrıntıları korur. Daha ağır hesaplama.")
    _smooth_mode.get_popup().set_item_tooltip(2,"Küçük pürüzleri giderir, büyük arazi şeklini korur.")
    _smooth_mode.item_selected.connect(func(_index: int): _refresh_tool_help())
    _weather_mode = OptionButton.new()
    _weather_mode.add_item("Yamaç Aşınması",0)
    _weather_mode.add_item("Su Aşınması",1)
    _weather_mode.tooltip_text = "Yamaç: 3 aşınma geçişi. Su: D8 yönlü, kapalı alanlı tek tortu geçişi."
    _weather_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _advanced_row.add_child(_weather_mode)
    _weather_mode.visible = false
    _weather_mode.item_selected.connect(func(_index: int): _refresh_tool_help())
    _weather_mode.get_popup().set_item_tooltip(0,"Dik yamaçlardaki malzemeyi aşağı taşır.")
    _weather_mode.get_popup().set_item_tooltip(1,"Akış yönüne göre aşındırır ve tortu biriktirir.")

    var profile_row: HBoxContainer = HBoxContainer.new()
    content.add_child(profile_row)
    var profile_label: Label = Label.new()
    profile_label.text = "Görüş"
    profile_label.custom_minimum_size.x = 58
    profile_row.add_child(profile_label)
    _profile_select = OptionButton.new()
    _profile_select.add_item("Yakın",5)
    _profile_select.add_item("Orta",6)
    _profile_select.add_item("Tam",7)
    _profile_select.select(2)
    _profile_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _profile_select.disabled = true
    _profile_select.tooltip_text = "Görüş mesafesi LOD sayısını değiştirir; yükseklik verisi aynı kalır."
    _profile_select.item_selected.connect(_view_profile_changed)
    profile_row.add_child(_profile_select)
    var diagnostics_button: Button = Button.new()
    diagnostics_button.text = "Kontrol"
    diagnostics_button.tooltip_text = "Bölge, giriş, temas ve düzenleme bilgilerini göster."
    diagnostics_button.pressed.connect(_toggle_drop_trace)
    diagnostics_button.text = "Drop kaydı"
    diagnostics_button.tooltip_text = "30 saniyelik kare/fırça ölçümü başlat; yeniden dokunarak bitir. JSON kullanıcı klasörüne kaydedilir."
    _drop_button=diagnostics_button
    profile_row.add_child(diagnostics_button)

    # One small contextual row instead of another tall mobile dock.
    _layer_row = HBoxContainer.new()
    _layer_row.add_theme_constant_override("separation", 3)
    _layer_row.hide() # unavailable layer system must not occupy mobile screen
    content.add_child(_layer_row)
    _layer_enable = Button.new()
    _layer_enable.text = "Katmanlar"
    _layer_enable.tooltip_text = "Katman sistemi henüz etkin değil."
    _layer_enable.disabled = true
    _layer_row.add_child(_layer_enable)
    _layer_select = OptionButton.new()
    _layer_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _layer_select.disabled = true
    _layer_row.add_child(_layer_select)
    _layer_add = Button.new()
    _layer_add.text = "+"
    _layer_add.tooltip_text = "Bağımsız şekillendirme katmanı ekle (en fazla 8)."
    _layer_add.disabled = true
    _layer_row.add_child(_layer_add)
    _layer_visible = CheckButton.new()
    _layer_visible.text = "Açık"
    _layer_visible.tooltip_text = "Seçilen katmanı göster veya gizle."
    _layer_visible.disabled = true
    _layer_row.add_child(_layer_visible)
    _layer_restore = Button.new()
    _layer_restore.text = "Kurtar"
    _layer_restore.tooltip_text = "Katman kurtarma henüz etkin değil."
    _layer_restore.disabled = true
    _layer_row.add_child(_layer_restore)
    _refresh_layer_ui()
    _layer_row.hide()

    _stats_label = Label.new()
    _stats_label.text = "Bölge: -"
    _stats_label.modulate.a = 0.7
    content.add_child(_stats_label)
    _status = Label.new()
    _set_status("Create terrain or select an existing one.")
    _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    content.add_child(_status)

    var selection: EditorSelection = get_editor_interface().get_selection()
    selection.selection_changed.connect(_on_selection_changed)
    scene_changed.connect(_on_scene_changed)
    set_process(true)
    call_deferred("_on_selection_changed")
    call_deferred("_bind_workspace_preview_environment")

func _exit_tree() -> void:
    _restore_workspace_preview_environment()
    if _source_inspector!=null:
        remove_inspector_plugin(_source_inspector)
        _source_inspector=null
    if _paint_inspector!=null:
        remove_inspector_plugin(_paint_inspector)
        _paint_inspector=null
    if _drop_active:
        _stop_drop_trace()
    _finish_stroke()
    _brush.shutdown_advanced()
    var selection: EditorSelection = get_editor_interface().get_selection()
    if selection.selection_changed.is_connected(_on_selection_changed):
        selection.selection_changed.disconnect(_on_selection_changed)
    if scene_changed.is_connected(_on_scene_changed):
        scene_changed.disconnect(_on_scene_changed)
    if _toolbar != null:
        remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
        _toolbar.queue_free()
    _active = null

func _apply_material_preview(category: String,id: String,meters: float,depth: float,rough: float) -> bool:
    if not is_instance_valid(_active) or _brush.advanced_busy() or _stroke_active:
        _material_browser.detail.text="Önce araziyi seç ve fırça işlemini bitir."
        _material_browser.loaded_label.text=_material_browser.detail.text
        return false
    if not _material_browser.draft_can_apply():
        _material_browser.loaded_label.text="Gelişmiş taslak yalnız kürede; araziye aktarım henüz yok. Sıfırla veya taslağı koru."
        return false
    var result: String=preload("res://addons/terraforge_native/material_slot.gd").apply(_active,category,id,meters,depth,rough)
    if not result.is_empty():
        _material_browser.loaded_label.text=result
        _material_browser.detail.text=result
        return false
    _paint_slot=int(_active.get("material").call("get_shader_param","tf_pbr_preview_slot"))
    _set_material_preview_channel(0,_material_browser.relief_box.value)
    _set_triplanar(_material_browser.triplanar_box.button_pressed)
    _refresh_material_slots()
    _material_browser.loaded_label.text="Uygulandı: "+id+" | Önizleme açık"
    return true

func _set_material_preview_channel(channel: int, relief: float) -> void:
    if not is_instance_valid(_active):
        return
    var material: Object=_active.get("material")
    if material!=null:
        var preview_active:=int(material.call("get_shader_param","tf_pbr_preview_slot"))>=0
        material.call("set_shader_param","tf_pbr_debug_channel",clampi(channel,0,4) if preview_active else 0)
        material.call("set_shader_param","tf_pbr_relief",clampf(relief,0.0,0.20))

func _clear_material_preview() -> void:
    if is_instance_valid(_active):
        var material: Object=_active.get("material")
        if material!=null:
            material.call("set_shader_param","tf_pbr_preview_slot",-1)
            material.call("set_shader_param","tf_pbr_debug_channel",0)
    _material_browser.loaded_label.text="Önizleme kapalı; arazi boyaması değişmedi."

func _show_material_browser() -> void:
    if _brush.advanced_busy():
        _set_status("Arazi işlemi sürüyor; bitince materyal panelini aç.")
        return
    _finish_stroke()
    _toggle_brush(false)
    _popup.hide()
    if not is_instance_valid(_active):
        _on_selection_changed()
    var enabled:=false
    if is_instance_valid(_active):
        var material: Object=_active.get("material")
        if material!=null:
            enabled=bool(material.call("get_shader_param","tf_triplanar_enabled"))
            _material_browser.relief_box.set_value_no_signal(float(material.call("get_shader_param","tf_pbr_relief")))
            _material_browser.channel_select.select(clampi(int(material.call("get_shader_param","tf_pbr_debug_channel")),0,4))
    _material_browser.triplanar_box.set_pressed_no_signal(enabled)
    _material_browser.paint_radius.set_value_no_signal(_paint_radius)
    _material_browser.reload_preview()
    if _material_reload_settings:
        _sync_catalog_asset()
        _material_reload_settings=false
    else:
        _refresh_material_slots()
    var screen_size: Vector2i=get_editor_interface().get_base_control().get_window().size
    var desired: Vector2i=_material_browser.popup_dimensions(screen_size)
    _material_browser.prepare_layout(Vector2(desired)-Vector2(32,32))
    _material_popup.popup_centered_clamped(desired,0.94)
    _material_browser.prepare_layout(Vector2(_material_popup.size)/_material_popup.content_scale_factor-Vector2(32,32))
    _material_browser.open_sphere()

func _find_catalog_asset() -> Object:
    if not is_instance_valid(_active):
        return null
    var assets: Object=_active.get("assets")
    if assets==null:
        return null
    var expected: String="TF:"+_material_browser.selected_id()
    for i in range(int(assets.call("get_texture_count"))):
        var asset: Object=assets.call("get_texture_asset",i)
        if asset!=null and str(asset.call("get_asset_name"))==expected:
            return asset
    return null

func _refresh_material_slots() -> void:
    var names: Array[String]=[]
    var selected: int=-1
    if is_instance_valid(_active):
        var assets: Object=_active.get("assets")
        if assets!=null:
            for i in range(int(assets.call("get_texture_count"))):
                var asset: Object=assets.call("get_texture_asset",i)
                var name_text: String=str(asset.call("get_asset_name")) if asset!=null else "Boş"
                names.append(name_text.trim_prefix("TF:"))
                if name_text=="TF:"+_material_browser.selected_id():
                    selected=i
    _material_browser.set_loaded_slots(names,selected)
    _material_browser.loaded_label.text="Yüklü slot %d / 6 | %s"%[names.size(),"Seçili: "+names[selected] if selected>=0 else "Seçili materyal henüz yüklenmedi"]

func _sync_catalog_asset() -> void:
    var asset: Object=_find_catalog_asset()
    if asset!=null:
        _material_browser.meters_box.set_value_no_signal(2.0/maxf(float(asset.call("get_uv_scale")),0.001))
        _material_browser.depth_box.set_value_no_signal(float(asset.call("get_normal_depth")))
        _material_browser.rough_box.set_value_no_signal(float(asset.call("get_roughness")))
    _material_browser.refresh_sphere()
    _refresh_material_slots()

func _select_loaded_material(slot: int) -> void:
    if not is_instance_valid(_active):
        return
    var assets: Object=_active.get("assets")
    if assets==null or slot<0 or slot>=int(assets.call("get_texture_count")):
        return
    var asset: Object=assets.call("get_texture_asset",slot)
    if asset!=null:
        _material_browser.select_catalog_id(str(asset.call("get_asset_name")).trim_prefix("TF:"))

func _inspect_material_asset() -> void:
    if _brush.advanced_busy():
        return
    var asset: Object=_find_catalog_asset()
    if asset==null:
        _material_browser.loaded_label.text="Önce Önizle / Uygula ile materyali yükle."
        return
    _finish_stroke()
    _toggle_brush(false)
    _material_popup.hide()
    _material_reload_settings=true
    get_editor_interface().inspect_object(asset,"",true)

func _start_material_paint(rule_mode: bool) -> bool:
    _finish_stroke()
    if rule_mode and (_material_browser.auto_min_h.value>_material_browser.auto_max_h.value or _material_browser.auto_min_slope.value>_material_browser.auto_max_slope.value):
        _material_browser.loaded_label.text="Alt sınır üst sınırdan büyük olamaz."
        return false
    if not _apply_material_preview(_material_browser.selected_category(),_material_browser.selected_id(),_material_browser.meters_box.value,_material_browser.depth_box.value,_material_browser.rough_box.value):
        return false
    _clear_material_preview()
    var tool:=10 if rule_mode else 9
    _tool_select.select(tool)
    _on_tool_changed(tool)
    _radius.value=clampf(_material_browser.paint_radius.value,0.5,4.0)
    _material_popup.hide()
    _toggle_brush(true)
    _last_input_result="Boyama açık: "+_material_browser.selected_id()+". Arazide sürükle."
    _set_status(_last_input_result)
    return true

func _toggle_popup() -> void:
    if _popup.visible:
        _popup.hide()
        return
    var window_size: Vector2i = get_editor_interface().get_base_control().get_window().size
    var button_position: Vector2i = Vector2i(_menu_button.get_screen_position())
    var width: int = mini(440, maxi(240, window_size.x - 16))
    var required_height: int = 490 if _advanced_row.visible else 450
    var height: int = mini(required_height, maxi(180, window_size.y - 16))
    var x: int = clampi(button_position.x, 0, maxi(0, window_size.x - width))
    var y: int = clampi(
        button_position.y + int(_menu_button.size.y) + 3,
        0, maxi(0, window_size.y - height)
    )
    # The popup can consume the release event; close any active stroke first.
    _finish_stroke()
    _touch_session = false
    _touch_index = -1
    _multi_touch = false
    _sync_view_profile()
    _popup.popup(Rect2i(Vector2i(x, y), Vector2i(width, height)))

func _radius_changed(value: float) -> void:
    _radius_display.text = "%.2fm" % value
    if _current_tool in [9,10]:
        _paint_radius=value

func _strength_changed(value: float) -> void:
    _strength_display.text = "%.1f" % value


func _process(delta: float) -> void:
    if not _drop_active:
        _process_body(delta)
        return
    var started := Time.get_ticks_usec()
    var interval := started-_drop_previous_frame if _drop_previous_frame>0 else 0
    _drop_previous_frame=started
    _process_body(delta)
    var process_us := Time.get_ticks_usec()-started
    _drop_rows.append([started-_drop_started,interval,process_us,_drop_input_count,_drop_input_us,_drop_ray_count,_drop_ray_us,_drop_ray_max_us,_drop_pump_us,_drop_advanced_us,_drop_status_us,_brush.trace_write_count,_brush.trace_write_us,_brush.trace_publish_us,_brush.trace_payload_bytes,_brush.trace_samples,_brush.trace_history_us,_corridor_tool,_corridor_radius,int(_stroke_active),int(_brush.advanced_busy()),int(_brush_button.button_pressed),_stroke_sampler.pending_count(),int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS),_drop_dispatch_us,_drop_poll_us,_drop_sync_us,_stroke_sampler.oldest_age_us(),_drop_taken_age_us,_drop_canceled,_brush.trace_validate_us,_brush.trace_pixel_us,_brush.trace_join_us,_brush.trace_verify_us,_brush.trace_commit_us,_brush.trace_worker_us,_drop_follow_age_us,_drop_follow_error_m,_drop_follow_commits])
    _reset_drop_counters()
    if _drop_rows.size()>=DROP_LIMIT or started-_drop_started>=30000000:
        _stop_drop_trace()

func _reset_drop_counters() -> void:
    _drop_ray_count=0
    _drop_ray_us=0
    _drop_ray_max_us=0
    _drop_input_us=0
    _drop_input_count=0
    _drop_pump_us=0
    _drop_dispatch_us=0
    _drop_poll_us=0
    _drop_sync_us=0
    _drop_taken_age_us=0
    _drop_canceled=0
    _drop_follow_age_us=0
    _drop_follow_error_m=-1.0
    _drop_follow_commits=0
    _drop_advanced_us=0
    _drop_status_us=0
    _brush.reset_trace_counters()

func _toggle_drop_trace() -> void:
    if _drop_active:
        _stop_drop_trace()
    else:
        _start_drop_trace()
    _popup.hide()

func _start_drop_trace() -> void:
    _drop_rows=[]
    _drop_started=Time.get_ticks_usec()
    _drop_previous_frame=0
    _reset_drop_counters()
    _drop_meta={"schema":3,"device":OS.get_model_name(),"os":OS.get_name(),"godot":Engine.get_version_info(),"renderer":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name(),"viewport":str(get_editor_interface().get_editor_viewport_3d(0).size),"scene":str(get_editor_interface().get_edited_scene_root().scene_file_path) if get_editor_interface().get_edited_scene_root()!=null else ""}
    if is_instance_valid(_active):
        _drop_meta["spacing"]=_active.get("vertex_spacing")
        _drop_meta["region_size"]=_active.call("get_region_size")
        _drop_meta["lods"]=_active.get("mesh_lods")
        _drop_meta["collision_mode"]=_active.get("collision_mode")
        _drop_meta["regions"]=_active.get("data").call("get_region_count")
    _drop_active=true
    _brush.trace_enabled=true
    _drop_button.text="Kaydı bitir"
    print("TerraForge drop trace started; 30 seconds maximum.")

func _stop_drop_trace() -> String:
    _drop_active=false
    _brush.trace_enabled=false
    _drop_button.text="Drop kaydı"
    var path := "user://TerraForge_Drop_%s.json" % str(Time.get_unix_time_from_system()).replace(".","_")
    var file := FileAccess.open(path,FileAccess.WRITE)
    if file==null:
        push_warning("TerraForge drop trace write failed: "+error_string(FileAccess.get_open_error()))
        return ""
    file.store_string(JSON.stringify({"meta":_drop_meta,"columns":DROP_COLUMNS,"rows":_drop_rows,"notes":"Frame callback intervals, not GPU timings; event counters may precede frame, render/physics monitors editor-wide and may lag. Native upload bytes estimated. Trace overhead nonzero. Follow age is accepted world-point to CPU commit, not hardware touch/display latency; world error uses latest accepted hit, not screen pixels."}))
    file.close()
    print("TerraForge drop trace: "+ProjectSettings.globalize_path(path))
    _set_status("Drop kaydı kaydedildi: "+path.get_file())
    return path

func _process_body(_delta: float) -> void:
    var advanced_started := Time.get_ticks_usec() if _drop_active else 0
    # Drain discarded work even after a scene switch or interrupted gesture.
    if _brush.smooth_busy() and (not _stroke_active or not _is_basic() or not is_instance_valid(_active)):
        _brush.cancel_smooth()
        _brush.poll_smooth()
    var corridor := _brush.poll_corridor()
    if not corridor.is_empty():
        _changed_count += _brush.last_changed_cells if str(corridor["error"]).is_empty() else 0
        _last_input_result = str(corridor["error"]) if not str(corridor["error"]).is_empty() else "Corridor edited %d samples." % _brush.last_changed_cells
        _set_status(_last_input_result)
    var weather := _brush.poll_weather()
    if not weather.is_empty():
        _changed_count += _brush.last_changed_cells if str(weather["error"]).is_empty() else 0
        _last_input_result = str(weather["error"]) if not str(weather["error"]).is_empty() else "Weather edited %d samples." % _brush.last_changed_cells
        _set_status(_last_input_result)
    if _drop_active:
        _drop_advanced_us+=Time.get_ticks_usec()-advanced_started
    if not is_instance_valid(_active):
        return
    # A single native dab is an indivisible main-thread transaction for now.
    # Never catch up by executing multiple expensive dabs in one frame.
    var pump_started := Time.get_ticks_usec() if _drop_active else 0
    _pump_basic()
    _pump_paint()
    if _drop_active:
        _drop_pump_us+=Time.get_ticks_usec()-pump_started
    var now := Time.get_ticks_msec()
    if now - _last_stats_update_ms < 200:
        return
    _last_stats_update_ms = now
    var view := get_editor_interface().get_editor_viewport_3d(0)
    if view != null:
        var camera := view.get_camera_3d()
        if camera != null and _active.call("get_camera") != camera:
            _active.call("set_camera",camera)
    if _popup.visible:
        var data: Object = _active.get("data")
        if data == null:
            return
        if _profile_select.get_selected_id() != int(_active.get("mesh_lods")):
            _sync_view_profile()
        _stats_label.text = "Float32 | %d bölge | %d LOD\nGirdi %d | Temas %d | Düzenleme %d" % [int(data.call("get_region_count")),int(_active.get("mesh_lods")),_input_count,_hit_count,_changed_count]
        if _brush_button.button_pressed:
            _status.text = _tr_status(_last_input_result)

func _refresh_layer_ui() -> void:
    _layer_enable.visible = true
    _layer_enable.disabled = true
    _layer_enable.tooltip_text = "Native katman sistemi henüz hazır değil."
    _layer_select.hide()
    _layer_add.hide()
    _layer_visible.hide()
    _layer_restore.hide()

func _sync_view_profile() -> void:
    if not is_instance_valid(_profile_select):
        return
    _profile_select.disabled = not is_instance_valid(_active)
    if not is_instance_valid(_active):
        return
    var mesh_size := int(_active.get("mesh_size"))
    var spacing := float(_active.get("vertex_spacing"))
    var lods := int(_active.get("mesh_lods"))
    for i in range(3):
        var levels := _profile_select.get_item_id(i)
        var half_width := (2.0*mesh_size+2.0)*spacing*pow(2.0,levels-1)
        var label := ["Yakın","Orta","Tam"][i] as String
        _profile_select.set_item_text(i,"%s %.0fm" % [label,half_width])
    var index := _profile_select.get_item_index(lods)
    if index >= 0:
        _profile_select.select(index)
    else:
        # Do not mutate a pre-existing custom profile just by selecting a node.
        _profile_select.select(-1)
    _profile_select.tooltip_text = "Yaklaşık görüş yarıçapı. Seçim sahnenin LOD sayısını değiştirir; yakın çözünürlük korunur."

func _view_profile_changed(index: int) -> void:
    if not is_instance_valid(_active) or index < 0 or index >= 3:
        return
    var levels := _profile_select.get_item_id(index)
    var old := int(_active.get("mesh_lods"))
    if old == levels:
        return
    _finish_stroke()
    _touch_session = false
    _touch_index = -1
    _multi_touch = false
    _brush_button.set_pressed_no_signal(false)
    _brush_button.text = "Fırça"
    # Undoable explicit scene property change; no automatic rebuilding on camera moves.
    var undo_redo := get_undo_redo()
    undo_redo.create_action("TerraForge görüş mesafesi",UndoRedo.MERGE_DISABLE,_active)
    undo_redo.add_do_property(_active,"mesh_lods",levels)
    undo_redo.add_undo_property(_active,"mesh_lods",old)
    undo_redo.commit_action()
    _sync_view_profile()
    _last_input_result = "View updated; Brush OFF. Near resolution unchanged."
    _set_status(_last_input_result)

func _on_tool_changed(tool: int) -> void:
    _finish_stroke()
    var old_paint:=_current_tool in [9,10]
    var new_paint:=tool in [9,10]
    if new_paint and not old_paint:
        _sculpt_radius=_radius.value
        _radius.min_value=0.5
        _radius.max_value=4.0
        _radius.step=0.25
        _radius.value=clampf(_paint_radius,0.5,4.0)
    elif old_paint and not new_paint:
        _paint_radius=_radius.value
        _radius.min_value=1.0
        _radius.max_value=36.0
        _radius.step=0.5
        _radius.value=_sculpt_radius
    _strength.editable=not new_paint
    _strength.tooltip_text="Sert kenarlı boya: güç kullanılmıyor." if new_paint else "Seçili aracın etki gücü."
    _current_tool = tool
    _advanced_row.visible = tool in [2,6,7,8]
    _advanced_label.text = "Yükselti" if tool==6 else ("Yöntem" if tool in [2,8] else "Şekil")
    _stamp_preset.visible = tool==7
    _sync_stamp_angle()
    _ramp_rise.visible = tool==6
    _ramp_profile.visible = tool==6
    _ramp_curve.visible = tool==6
    _weather_mode.visible = tool==8
    _smooth_mode.visible = tool==2
    _refresh_tool_help()
    if tool==6:
        _set_status("Rampa: başlangıçtan bitişe sürükle; 2–24 m uzunluk, en fazla 7 m yarıçap.")
    elif tool==7:
        _set_status("Damga: dokun ve bırak. Yarıçap 7 m veya daha küçük.")
    elif tool==8:
        _set_status("Weather: touch area, release to apply one pass.")
    elif new_paint:
        _set_status("Boyama: Materyaller > Boya ile materyal seç ve başlat.")
    else:
        _set_status("Ridge/Valley: draw a path, release to apply." if tool in [4,5] else "Brush ON: drag to edit native heights.")

func _sync_stamp_angle() -> void:
    if is_instance_valid(_stamp_angle):
        _stamp_angle.visible=_current_tool==7 and _stamp_preset.selected==2

func _refresh_tool_help() -> void:
    if not is_instance_valid(_tool_help):
        return
    var index := _tool_select.selected
    if index<0:
        _tool_help.text="Bir araç seç."
        return
    var description := _tool_select.get_popup().get_item_tooltip(index)
    if index==2 and is_instance_valid(_smooth_mode):
        description=_smooth_mode.get_popup().get_item_tooltip(clampi(_smooth_mode.selected,0,2))
        _smooth_mode.tooltip_text=description
    if index==8 and is_instance_valid(_weather_mode):
        description="Dokun ve bırak. "+_weather_mode.get_popup().get_item_tooltip(clampi(_weather_mode.selected,0,1))
    _tool_help.text=description
    _tool_select.tooltip_text=description

func _tr_status(message: String) -> String:
    # Presentation only: raw backend status and CI contracts stay unchanged.
    var exact := {
        "Brush OFF": "Fırça kapalı",
        "Brush ON: touch the terrain surface.": "Fırça açık: araziye dokun.",
        "Brush ON: drag to edit native heights.": "Fırça açık: sürükleyerek şekillendir.",
        "Create terrain or select an existing one.": "Arazi oluştur veya mevcut araziyi seç.",
        "Native terrain selected": "Arazi seçildi.",
        "View updated; Brush OFF. Near resolution unchanged.": "Görüş güncellendi; fırça kapalı. Yakın çözünürlük aynı.",
        "Ridge/Valley: draw a path, release to apply.": "Dağ sırtı / Vadi: hat çiz, bırakınca uygula.",
        "Weather: touch area, release to apply one pass.": "Aşındır: alana dokun, bırakınca bir işlem uygula.",
        "Open a Node3D scene; native extension required.": "Node3D sahnesi aç; native eklenti gerekli.",
        "Native extension unavailable.": "Native eklenti yüklenemedi.",
        "Native shader missing.": "Arazi shader dosyası eksik.",
        "Native initialization failed.": "Arazi başlatılamadı.",
        "Native region creation failed.": "Bölge oluşturulamadı.",
        "Native region count mismatch.": "Bölge sayısı uyuşmuyor.",
        "Cannot create native data directory.": "Arazi veri klasörü oluşturulamadı.",
        "Create or select native terrain first.": "Önce arazi oluştur veya seç.",
        "No native terrain selected.": "Arazi seçilmedi.",
        "Cannot create native data directory; scene not saved.": "Veri klasörü oluşturulamadı; sahne kaydedilmedi.",
        "Surface externalization failed; scene not saved.": "Dokular ayrı dosyaya taşınamadı; sahne kaydedilmedi.",
        "Terrain and scene saved; verified backup retained.": "Arazi ve sahne kaydedildi; doğrulanmış yedek korundu.",
        "Corridor cancelled.": "Hat işlemi iptal edildi.",
        "Weather cancelled.": "Aşındırma iptal edildi.",
        "Path too long; release and draw a shorter corridor.": "Hat çok uzun; bırakıp daha kısa bir hat çiz.",
        "Native data not ready.": "Arazi verisi hazır değil.",
        "Path left editable surface; action cancelled.": "Hat düzenlenebilir yüzeyin dışına çıktı; işlem iptal.",
        "Input received; terrain ray missed.": "Girdi alındı; araziye temas edilemedi.",
        "Weather: release to apply.": "Aşındır: uygulamak için bırak.",
        "Surface hit; no new height change (spacing/flat tool/edge).": "Yüzeye temas edildi; yeni yükseklik değişimi yok.",
        "No native terrain attached.": "Arazi bağlı değil.",
        "Native data object missing.": "Arazi veri nesnesi eksik.",
        "Native active region resource missing.": "Etkin bölge kaynağı eksik.",
        "Unsupported native brush.": "Desteklenmeyen fırça.",
        "Brush footprint exceeds grid budget; reduce radius for this spacing.": "Fırça işlem sınırını aştı; yarıçapı küçült.",
        "Flatten target is outside editable terrain.": "Düzleştirme hedefi düzenlenebilir alan dışında.",
        "Height out of bounds; dab rejected.": "Yükseklik sınır dışı; işlem reddedildi.",
        "Invalid corridor tool or power.": "Hat aracı veya gücü geçersiz.",
        "Corridor height out of bounds; no changes made.": "Hat yüksekliği sınır dışı; değişiklik yapılmadı.",
        "Corridor has no editable samples.": "Hatta düzenlenebilir örnek yok.",
        "Invalid Weather center or size.": "Aşındırma merkezi veya yarıçapı geçersiz.",
        "Invalid Weather grid.": "Aşındırma ızgarası geçersiz.",
        "Weather footprint exceeds grid budget.": "Aşındırma alanı işlem sınırını aştı.",
        "Weather: no movable material at this slope.": "Bu eğimde taşınabilir malzeme yok.",
        "Nothing to undo.": "Geri alınacak işlem yok.",
        "Undo unavailable.": "Geri alma yapılamadı.",
        "Native undo applied.": "İşlem geri alındı.",
        "Nothing to redo.": "Yinelenecek işlem yok.",
        "Redo unavailable.": "Yineleme yapılamadı.",
        "Native redo applied.": "İşlem yinelendi.",
        "Cannot create snapshot folder.": "Yedek klasörü oluşturulamadı.",
        "Backup manifest write failed; live directory untouched.": "Yedek manifesti yazılamadı; mevcut veriye dokunulmadı.",
        "No verified backup for current save.": "Bu kayıt için doğrulanmış yedek yok.",
        "Invalid corridor parameters.": "Hat ayarları geçersiz.",
        "Invalid corridor point.": "Hat noktası geçersiz.",
        "Corridor exceeds 256m; draw shorter paths.": "Hat 256 metreyi aştı; daha kısa çiz.",
        "Corridor work budget exceeded; use a shorter or narrower path.": "Hat işlem sınırını aştı; daha kısa veya dar çiz.",
        "Corridor sample budget exceeded; draw shorter paths.": "Hat örnek sınırını aştı; daha kısa çiz.",
        "Invalid Weather footprint.": "Aşındırma alanı geçersiz.",
        "Invalid Weather source.": "Aşındırma kaynak verisi geçersiz.",
        "Flow routing incomplete; no changes made.": "Akış hesabı tamamlanamadı; değişiklik yapılmadı.",
        "Weather relief limit exceeded; reduce Size or Power.": "Aşındırma yükseklik sınırı aşıldı; yarıçapı veya gücü azalt.",
        "Weather mass validation failed.": "Malzeme dengesi doğrulanamadı."
    }
    if exact.has(message):
        return str(exact[message])
    var result := message
    # Only known dynamic message families; preserve coordinates and paths.
    result = result.replace("External surface texture missing: ","Yüzey dokusu eksik: ")
    result = result.replace("Verified backup saved; scene save failed: ","Yedek doğrulandı; sahne kaydedilemedi: ")
    result = result.replace("Native region count ","Bölge sayısı ")
    result = result.replace(" outside 1..64."," 1–64 aralığı dışında.")
    result = result.replace("Native active list ","Etkin bölge listesi ")
    result = result.replace(" != count "," / beklenen ")
    result = result.replace("Duplicate native location ","Tekrarlanan bölge konumu ")
    result = result.replace("RF source invalid at ","Geçersiz Float32 kaynak: ")
    result = result.replace("; do not edit converted data.","; dönüştürülmüş veriyi düzenleme.")
    result = result.replace("Native grid invalid: ","Geçersiz arazi ızgarası: ")
    result = result.replace("Raise: no editable samples at ","Yükselt: düzenlenebilir örnek yok, konum ")
    result = result.replace(" (grid "," (ızgara ")
    result = result.replace("Native write readback mismatch: ","Yazılan veri doğrulanamadı: ")
    result = result.replace("Backup blocked: invalid RF map at ","Yedek engellendi; geçersiz Float32 harita: ")
    result = result.replace("Native backup failed: ","Arazi yedeği başarısız: ")
    result = result.replace("Backup readback failed at ","Yedek doğrulanamadı: ")
    result = result.replace("; live directory untouched.","; mevcut veriye dokunulmadı.")
    result = result.replace("Scene region write mismatch at ","Bölge kaydı uyuşmuyor: ")
    result = result.replace(". Verified backup: ",". Doğrulanmış yedek: ")
    result = result.replace("Corridor edited ","Hat işlemi: ")
    result = result.replace(" samples."," örnek değişti.")
    result = result.replace("Weather edited ","Aşındırma: ")
    result = result.replace("Edited ","Düzenlenen ")
    result = result.replace(" samples in last dab."," örnek (son dokunuş).")
    result = result.replace("Path ","Hat ")
    result = result.replace(" points | release to apply"," nokta | bırakınca uygula")
    result = result.replace(" regions created. Save terrain and scene."," bölge oluşturuldu. Araziyi ve sahneyi kaydet.")
    result = result.replace(" RF saved ("," Float32 kaydedildi (")
    result = result.replace(" regions). Backup: "," bölge). Yedek: ")
    return result

func _set_status(message: String) -> void:
    var started := Time.get_ticks_usec() if _drop_active else 0
    _raw_status = message
    if is_instance_valid(_status):
        var translated := _tr_status(message)
        if _status.text!=translated:
            _status.text=translated
    if _drop_active:
        _drop_status_us+=Time.get_ticks_usec()-started

func _handles(object: Object) -> bool:
    return object is Node3D and object.is_class("Terrain3D") and object.has_meta("terraforge_native_workspace")

func _edit(object: Object) -> void:
    if _handles(object):
        _set_active(object as Node3D)

func _set_active(node: Node3D) -> void:
    if _active == node:
        return
    _finish_stroke()
    _active = node
    _paint_history.reset()
    _paint_slot=-1
    _material_reload_settings=true
    _brush.attach(node)
    if is_instance_valid(node) and str(node.get("data_directory")).is_empty():
        if not _ensure_data_directory(node):
            push_warning("TerraForge: cannot assign native data directory; use panel Save before closing.")
    _sync_view_profile()
    _touch_session = false
    _touch_index = -1
    _multi_touch = false
    _input_count = 0
    _hit_count = 0
    _changed_count = 0
    _brush_button.set_pressed_no_signal(false)
    _brush_button.text = "Fırça"
    _set_status("Native terrain selected" if node != null else "Create terrain or select an existing one.")

func _on_scene_changed(_root: Node) -> void:
    _restore_workspace_preview_environment()
    _set_active(null)
    call_deferred("_on_selection_changed")
    call_deferred("_bind_workspace_preview_environment")

func _on_selection_changed() -> void:
    for node in get_editor_interface().get_selection().get_selected_nodes():
        if _handles(node):
            _set_active(node)
            return
    if not is_instance_valid(_active):
        var root := get_editor_interface().get_edited_scene_root()
        if root != null:
            var candidates: Array[Node3D] = []
            _find_workspaces(root,candidates)
            # Never silently select among multiple editable terrains.
            if candidates.size() == 1:
                _set_active(candidates[0])
                return
        _set_active(null)

func _find_workspaces(node: Node, result: Array[Node3D]) -> void:
    if _handles(node):
        result.append(node as Node3D)
    for child in node.get_children():
        _find_workspaces(child,result)

func _choose_new_size() -> void:
    var dialog := ConfirmationDialog.new()
    dialog.title = "TerraForge — Yeni arazi"
    dialog.dialog_text = "Float32 arazi | 25 cm"
    var options := OptionButton.new()
    options.add_item("128 × 128 m (1 bölge)",1)
    options.add_item("256 × 256 m (4 bölge)",2)
    options.add_item("512 × 512 m (16 bölge)",4)
    options.select(0)
    dialog.add_child(options)
    dialog.confirmed.connect(func():
        var side := options.get_selected_id()
        dialog.queue_free()
        _create_terrain(side)
    )
    dialog.canceled.connect(dialog.queue_free)
    get_editor_interface().get_base_control().add_child(dialog)
    dialog.popup_centered()
    
func _create_terrain(side: int) -> void:
    var root := get_editor_interface().get_edited_scene_root()
    if not root is Node3D or not ClassDB.can_instantiate("Terrain3D"):
        _set_status("Open a Node3D scene; native extension required.")
        return
    _bind_workspace_preview_environment()
    var terrain := ClassDB.instantiate("Terrain3D") as Node3D
    var material := ClassDB.instantiate("Terrain3DMaterial") as Resource
    if terrain == null or material == null:
        _set_status("Native extension unavailable.")
        return
    var shader := load("res://shaders/world_surface.gdshader") as Shader
    if shader == null:
        terrain.free()
        _set_status("Native shader missing.")
        return
    material.set("max_regions",64)
    material.set("world_background",0)
    material.set("texture_filtering",1)
    material.set("shader_override",shader)
    material.set("shader_override_enabled",true)
    terrain.set("material",material)
    terrain.set("vertex_spacing",0.25)
    terrain.set("mesh_size",16)
    terrain.set("mesh_lods",7)
    terrain.set("tessellation_level",0)
    terrain.set("cast_shadows",0)
    terrain.set("gi_mode",0)
    terrain.set("collision_mode",1)
    terrain.set("collision_radius",32)
    terrain.set("collision_shape_size",16)
    terrain.name = "TerraForgeTerrain"
    terrain.set_meta("terraforge_native_workspace",true)
    root.add_child(terrain,true)
    terrain.owner = root
    terrain.set("save_16_bit",false)
    if int(terrain.call("get_region_size")) != 512:
        terrain.call("change_region_size",512)
    var data: Object = terrain.get("data")
    if data == null or int(terrain.call("get_region_size")) != 512:
        terrain.free()
        _set_status("Native initialization failed.")
        return
    for z in range(side):
        for x in range(side):
            var region: Resource = data.call("add_region_blank",Vector2i(x,z),false)
            if region == null:
                terrain.free()
                _set_status("Native region creation failed.")
                return
    data.call("update_maps",3,true,false)
    if int(data.call("get_region_count")) != side*side:
        terrain.free()
        _set_status("Native region count mismatch.")
        return
    for kind: String in ["soil","rock","sand","grass"]:
        var texture := ResourceLoader.load("res://world/"+kind+"_texture.res","Texture2D") as Texture2D
        if texture == null:
            terrain.free()
            _set_status("External surface texture missing: "+kind)
            return
        material.call("set_shader_param",kind+"_tex",texture)
    if not _ensure_data_directory(terrain):
        terrain.free()
        _set_status("Cannot create native data directory.")
        return
    material.call("set_show_checkered",false)
    var view := get_editor_interface().get_editor_viewport_3d(0)
    if view != null and view.get_camera_3d() != null:
        terrain.call("set_camera",view.get_camera_3d())
    var selection := get_editor_interface().get_selection()
    selection.clear()
    selection.add_node(terrain)
    _set_active(terrain)
    _set_status("Native %d regions created. Save terrain and scene." % (side*side))
    _popup.hide()

# Native Terrain3D persists modified regions on Godot EDITOR_PRE_SAVE.
# A new empty directory retains current data (no destructive reload).
func _ensure_data_directory(node: Node3D) -> bool:
    if not str(node.get("data_directory")).is_empty():
        return true
    var folder := "res://terraforge_data/native_"+Crypto.new().generate_random_bytes(12).hex_encode()
    if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
        return false
    node.call("set_data_directory",folder)
    return str(node.get("data_directory"))==folder

# Migrate existing embedded surface textures without replacing custom pixels.
# Explicit Save only; never read GPU textures per frame.
func _externalize_surfaces(node: Node3D) -> bool:
    var material: Resource = node.get("material")
    if material == null:
        return false
    var folder := str(node.get("data_directory")).path_join("surfaces")
    for kind: String in ["soil","rock","sand","grass"]:
        var value: Variant = material.call("get_shader_param",kind+"_tex")
        var texture: Texture2D = value if value is Texture2D else null
        if texture == null:
            # Terrain3D property storage holds the actual resource if getter returns RID.
            var params: Dictionary = material.call("_get_shader_parameters")
            var stored: Variant = params.get(kind+"_tex")
            texture = stored if stored is Texture2D else null
        if texture == null:
            return false
        if not texture.resource_path.is_empty() and not texture.resource_path.contains("::"):
            continue
        if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
            return false
        var path := folder.path_join(kind+"_"+Crypto.new().generate_random_bytes(8).hex_encode()+".res")
        if ResourceSaver.save(texture,path,ResourceSaver.FLAG_COMPRESS) != OK:
            return false
        var saved := ResourceLoader.load(path,"Texture2D",ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
        if saved == null or saved.get_size()!=texture.get_size():
            return false
        # Reload the exact saved resource rather than embed it in the scene.
        material.call("set_shader_param",kind+"_tex",saved)
    return true

func _toggle_brush(enabled: bool) -> void:
    if enabled and not is_instance_valid(_active):
        _on_selection_changed()
    if enabled and not is_instance_valid(_active):
        _brush_button.set_pressed_no_signal(false)
        _set_status("Create or select native terrain first.")
        return
    if not enabled:
        # Programmatic callers (Inspector, material popup) do not emit a toggle.
        # The input-forwarding guard reads button_pressed, not its label.
        _brush_button.set_pressed_no_signal(false)
        _finish_stroke()
        _brush.cancel_advanced()
        _touch_session = false
        _touch_index = -1
        _multi_touch = false
        _last_input_result = "Brush OFF"
    else:
        _brush_button.set_pressed_no_signal(true)
        _input_count = 0
        _hit_count = 0
        _changed_count = 0
        _last_input_result = "Brush ON: touch the terrain surface."
        _popup.hide()
    _brush_button.text = "Fırça açık" if enabled else "Fırça"

func _save_active() -> void:
    if _brush.advanced_busy():
        _set_status("Arazi işlemi hesaplanıyor; bitince yeniden dene.")
        return
    if _stroke_active and _is_basic() and _stroke_sampler.pending_count()>0:
        _set_status("Fırça işlemi sürüyor; tamamlanınca yeniden dene.")
        return
    _finish_stroke()
    if not is_instance_valid(_active):
        _set_status("No native terrain selected.")
        return
    if not _ensure_data_directory(_active):
        _set_status("Cannot create native data directory; scene not saved.")
        return
    if not _externalize_surfaces(_active):
        _set_status("Surface externalization failed; scene not saved.")
        return
    var result := _brush.save_snapshot()
    if not result.begins_with("Native RF saved"):
        _set_status(result)
        return
    # Native pre-save uses the live directory. Explicit backup already exists.
    _active.set("save_16_bit",false)
    var error := get_editor_interface().save_scene()
    if error!=OK:
        _set_status("Verified backup saved; scene save failed: "+error_string(error)+" | "+_brush.last_snapshot_path)
        return
    var verify_error := _brush.verify_scene_storage()
    if not verify_error.is_empty():
        _set_status(verify_error)
        return
    _last_input_result = "Terrain and scene saved; verified backup retained."
    _set_status(_last_input_result)

func _undo() -> void:
    if _brush.advanced_busy():
        _set_status("Arazi işlemi hesaplanıyor; bitince yeniden dene.")
        return
    if _stroke_active and _is_basic() and _stroke_sampler.pending_count()>0:
        _set_status("Fırça işlemi sürüyor; tamamlanınca yeniden dene.")
        return
    _finish_stroke()
    if is_instance_valid(_active):
        if _tool_select.selected in [9,10]:
            _paint_undo_redo(true)
        else:
            _set_status(_brush.undo())

func _redo() -> void:
    if _brush.advanced_busy():
        _set_status("Arazi işlemi hesaplanıyor; bitince yeniden dene.")
        return
    if _stroke_active and _is_basic() and _stroke_sampler.pending_count()>0:
        _set_status("Fırça işlemi sürüyor; tamamlanınca yeniden dene.")
        return
    _finish_stroke()
    if is_instance_valid(_active):
        if _tool_select.selected in [9,10]:
            _paint_undo_redo(false)
        else:
            _set_status(_brush.redo())

func _run_self_test() -> void:
    if not is_instance_valid(_active):
        _set_status("No native terrain selected.")
        return
    var data: Object = _active.get("data")
    _set_status("Float32 | %d bölge | %.2fm | %d LOD\nGirdi %d | Temas %d | Düzenleme %d\n%s" % [data.call("get_region_count"),_active.get("vertex_spacing"),_active.get("mesh_lods"),_input_count,_hit_count,_changed_count,_tr_status(_last_input_result)])

func _is_basic() -> bool:
    return _corridor_tool >= 0 and _corridor_tool <= 3

func _begin_basic(live: bool = false) -> void:
    _basic_error = ""
    _basic_dabs = 0
    _basic_max_us = 0
    _basic_chained_dispatches=0
    _basic_live_discarded=0
    _basic_live_sweeps=0
    _smooth_mode_at_press = _smooth_mode.get_selected_id() if _corridor_tool==2 else 0
    _basic_accepting = _stroke_sampler.begin(maxf(float(_active.get("vertex_spacing")),_corridor_radius*0.2),live)

func _offer_basic(point: Vector2) -> void:
    if not _basic_accepting:
        return
    if not _stroke_sampler.offer(point):
        # Explicit backpressure: keep accepted samples; never silently bridge
        # over the rejected input or grow the queue without bound.
        _basic_accepting = false
        _basic_error = "Fırça kuyruğu doldu; kalan hareket alınmadı. Daha kısa çiz."
        _set_status(_basic_error)

# Only chain a new async capture after a cheap completed commit. Never
# apply a second dab in the same pump; preserve exact sampled path.
# Conservative upper bound including the smoothing halo and SAT border.
# Keep the exact same native filter, only avoid worker round trip for tiny
# interactive footprints. FIFO replay stays on the reference worker path.
static func _small_smooth_sync(radius: float, spacing: float, mode: int) -> bool:
    if not is_finite(radius) or radius<=0.0 or not is_finite(spacing) or spacing<0.25 or mode<0 or mode>2:
        return false
    var r:=radius/spacing
    var broad:=maxi(1,roundi(r*0.35))
    var fine:=maxi(1,roundi(minf(1.0,radius)/spacing))
    var passes:=maxi(1,roundi(float(broad)/sqrt(2.0)))
    var k:=broad if mode==0 else (fine+2*passes if mode==1 else fine)
    var side:=ceilf(2.0*r)+3.0+2.0*k
    return side*side<=1024.0

func _trace_follow_commit() -> void:
    if not _drop_active or not _stroke_sampler.is_live() or _stroke_sampler.live_taken_at_us<=0:
        return
    _drop_follow_age_us=maxi(_drop_follow_age_us,Time.get_ticks_usec()-_stroke_sampler.live_taken_at_us)
    _drop_follow_error_m=maxf(_drop_follow_error_m,_stroke_sampler.live_commit_distance_m())
    _drop_follow_commits+=1

func _basic_async_required() -> bool:
    if not is_instance_valid(_active):
        return false
    var spacing := float(_active.get("vertex_spacing"))
    var side := 2.0*_corridor_radius/maxf(spacing,0.25)+2.0
    if _corridor_tool==2:
        return not (_stroke_sampler.is_live() and _small_smooth_sync(_corridor_radius,spacing,_smooth_mode_at_press))
    return side*side>=16384.0

static func _can_chain_basic(elapsed_us: int, budget_us: int, pending: int, async_required: bool) -> bool:
    return elapsed_us>=0 and elapsed_us<budget_us and pending>0 and async_required

func _dispatch_basic_worker(point: Vector2) -> void:
    var dispatch_error := _brush.start_smooth(point,_corridor_radius,_corridor_power,_smooth_mode_at_press) if _corridor_tool==2 else _brush.start_basic(point,_corridor_tool,_corridor_radius,_corridor_power)
    if not dispatch_error.is_empty():
        _basic_error=dispatch_error
        _finish_stroke(false)

func _pump_basic(chain_budget_us: int = BASIC_CHAIN_BUDGET_US) -> void:
    if not _stroke_active or not _is_basic() or not is_instance_valid(_active):
        return
    # At most one job in flight. A new capture may follow a cheap commit
    # only after it has completed; it sees the preceding committed heights.
    if _brush.smooth_busy():
        var poll_started := Time.get_ticks_usec()
        var outcome := _brush.poll_smooth(_stroke_sampler.live_should_discard())
        var poll_elapsed := Time.get_ticks_usec()-poll_started
        _basic_max_us=maxi(_basic_max_us,poll_elapsed)
        if _drop_active:
            _drop_poll_us+=poll_elapsed
        if outcome.is_empty():
            return
        var failure := str(outcome["error"])
        if not failure.is_empty():
            _basic_error=failure
            _finish_stroke(false)
            return
        if bool(outcome.get("discarded",false)):
            _basic_live_discarded+=1
            if _drop_active:
                _drop_canceled+=1
            _stroke_sampler.live_requeue_latest()
        else:
            _basic_dabs+=1
            _changed_count+=_brush.last_changed_cells
            _trace_follow_commit()
        _last_input_result="Fırça: %d örnek bekliyor." % _stroke_sampler.pending_count()
        _set_status(_last_input_result)
        if _stroke_active and _can_chain_basic(Time.get_ticks_usec()-poll_started,chain_budget_us,_stroke_sampler.pending_count(),_basic_async_required()):
            var chain_point: Vector2=_stroke_sampler.take_next()
            if _drop_active:
                _drop_taken_age_us=maxi(_drop_taken_age_us,_stroke_sampler.last_taken_age_us)
            var chain_started := Time.get_ticks_usec()
            _dispatch_basic_worker(chain_point)
            var chain_elapsed := Time.get_ticks_usec()-chain_started
            _basic_chained_dispatches+=1
            _basic_max_us=maxi(_basic_max_us,Time.get_ticks_usec()-poll_started)
            if _drop_active:
                _drop_dispatch_us+=chain_elapsed
        return
    if _stroke_sampler.pending_count()>0:
        var sweep_start:=_stroke_sampler.live_sweep_start(_corridor_radius)
        var point: Vector2 = _stroke_sampler.take_next()
        if _drop_active:
            _drop_taken_age_us=maxi(_drop_taken_age_us,_stroke_sampler.last_taken_age_us)
        var started := Time.get_ticks_usec()
        # Large basic dabs use the shared worker, small dabs stay synchronous.
        if _basic_async_required():
            _dispatch_basic_worker(point)
            var dispatch_elapsed := Time.get_ticks_usec()-started
            _basic_max_us=maxi(_basic_max_us,dispatch_elapsed)
            if _drop_active:
                _drop_dispatch_us+=dispatch_elapsed
            return
        var sweep: Dictionary={}
        if sweep_start.is_finite():
            sweep=_brush.dab_live_sweep(sweep_start,point,_corridor_tool,_corridor_radius,_corridor_power)
        var error: String
        if bool(sweep.get("used",false)):
            _basic_live_sweeps+=1
            error=str(sweep["error"])
        else:
            error=_brush.dab(Vector3(point.x,0.0,point.y),_corridor_tool,_corridor_radius,_corridor_power,true,_smooth_mode_at_press)
        var sync_elapsed := Time.get_ticks_usec()-started
        _basic_max_us=maxi(_basic_max_us,sync_elapsed)
        if _drop_active:
            _drop_sync_us+=sync_elapsed
        _basic_dabs += 1
        _changed_count += _brush.last_changed_cells
        if not error.is_empty():
            _basic_error = error
            _last_input_result = error
            _finish_stroke(false)
            return
        _trace_follow_commit()
        _last_input_result = _basic_error if not _basic_error.is_empty() else "Fırça: %d örnek bekliyor." % _stroke_sampler.pending_count()
    _set_status(_last_input_result)

func _finish_stroke(apply_path: bool = false) -> void:
    if _stroke_active and _corridor_tool in [9,10]:
        _stroke_sampler.cancel()
        var painted:=_paint_history.finish()
        _set_status("Boyama durdu: %d hücre." % painted)
    if _stroke_active and _is_basic():
        var dropped := _stroke_sampler.pending_count()
        if _brush.smooth_busy():
            _brush.cancel_smooth()
            dropped+=1
        if _drop_active:
            _drop_canceled+=dropped
        _stroke_sampler.cancel()
        _basic_accepting = false
        # Release: keep committed prefix; discard all uncommitted work.
        if not _basic_error.is_empty():
            _last_input_result = _basic_error
        elif dropped>0:
            _last_input_result = "Fırça durdu; %d gecikmiş örnek iptal." % dropped
        else:
            _last_input_result = "Fırça tamamlandı: %d uygulama." % _basic_dabs
        _set_status(_last_input_result)
    if _stroke_active and is_instance_valid(_active):
        if _corridor_tool in [4,5]:
            if apply_path and _corridor_error.is_empty() and not _corridor_points.is_empty():
                var result := _brush.start_corridor(_corridor_points,_corridor_tool,_corridor_radius,_corridor_power)
                _last_input_result = result if not result.is_empty() else "Dağ sırtı/vadi arka planda hesaplanıyor."
            elif not _corridor_error.is_empty():
                _last_input_result = _corridor_error
            else:
                _last_input_result = "Corridor cancelled."
            _set_status(_last_input_result)
        elif _corridor_tool==6:
            if apply_path and _corridor_error.is_empty() and _corridor_points.size()>=2:
                var result: String
                if _ramp_curve_at_press:
                    result=_brush.apply_curved(PackedVector2Array(_corridor_points),_corridor_radius,_ramp_rise_at_press,_ramp_profile_at_press)
                else:
                    result=_brush.apply_ramp(_corridor_points[0],_corridor_points[1],_corridor_radius,_ramp_rise_at_press,_ramp_profile_at_press)
                _last_input_result=result if not result.is_empty() else "Rampa uygulandı."
            else:
                _last_input_result=_corridor_error if not _corridor_error.is_empty() else "Rampa iptal edildi."
            _set_status(_last_input_result)
        elif _corridor_tool==7:
            if apply_path and _corridor_error.is_empty() and not _corridor_points.is_empty():
                var result := _brush.apply_stamp(_corridor_points[0],_corridor_radius,_corridor_power,_stamp_at_press,_stamp_angle_at_press)
                _last_input_result=result if not result.is_empty() else "Damga uygulandı."
            else:
                _last_input_result="Damga iptal edildi."
            _set_status(_last_input_result)
        elif _corridor_tool==8:
            if apply_path and _corridor_error.is_empty() and not _corridor_points.is_empty():
                var result := _brush.start_weather(_corridor_points[0],_corridor_radius,_corridor_power,_weather_mode_at_press)
                _last_input_result=result if not result.is_empty() else "Aşındırma arka planda hesaplanıyor."
            else:
                _last_input_result="Weather cancelled."
            _set_status(_last_input_result)
        else:
            _brush.end()
    _corridor_points.clear()
    _corridor_error = ""
    _corridor_length = 0.0
    _corridor_tool = -1
    _stroke_active = false

func _collect_corridor(hit: Vector3) -> void:
    if not _corridor_error.is_empty():
        return
    var point := Vector2(hit.x,hit.z)
    if not _corridor_points.is_empty():
        var segment := point.distance_to(_corridor_points.back())
        if segment<maxf(0.5,_corridor_radius*0.35):
            return
        if _corridor_length+segment>256.0 or _corridor_points.size()>=128:
            _corridor_error = "Path too long; release and draw a shorter corridor."
            _set_status(_corridor_error)
            return
        _corridor_length+=segment
    _corridor_points.append(point)
    _last_input_result = "Path %d points | release to apply" % _corridor_points.size()
    _set_status(_last_input_result)

func _collect_curved(hit: Vector3) -> void:
    if not _corridor_error.is_empty():
        return
    var point:=Vector2(hit.x,hit.z)
    if not _corridor_points.is_empty():
        var last: Vector2=_corridor_points.back()
        var segment:=last.distance_to(point)
        # Coarse path points match conservative overlap guard.
        if segment<maxf(0.5,2.0*_corridor_radius):
            return
        if _corridor_length+segment>256.0 or _corridor_points.size()>=64:
            _corridor_error="Kavisli yol sınırı; daha kısa çiz."
            _set_status(_corridor_error)
            return
        _corridor_length+=segment
    _corridor_points.append(point)

func _paint_at(camera: Camera3D, position: Vector2) -> void:
    if not is_instance_valid(_active) or not _stroke_active:
        return
    _input_count += 1
    # Weather is a single local action, not repeated per motion event.
    if _corridor_tool in [7,8] and not _corridor_points.is_empty():
        return
    var data: Object = _active.get("data")
    if data == null:
        _last_input_result = "Native data not ready."
        return
    if _active.call("get_camera") != camera:
        _active.call("set_camera",camera)
    var hit := _trace_ray(camera.project_ray_origin(position),camera.project_ray_normal(position))
    if not hit.is_finite() or absf(hit.x)>1e8 or absf(hit.y)>1e8 or absf(hit.z)>1e8:
        if _corridor_tool in [4,5,6,7,8]:
            _corridor_error = "Path left editable surface; action cancelled."
        elif _is_basic() or _corridor_tool in [9,10]:
            _stroke_sampler.break_path()
        _last_input_result = "Input received; terrain ray missed."
        _set_status(_last_input_result)
        return
    _hit_count += 1
    if _corridor_tool==6:
        if _ramp_curve_at_press:
            _collect_curved(hit)
            return
        if _corridor_error.is_empty():
            var point:=Vector2(hit.x,hit.z)
            if _corridor_points.is_empty():
                _corridor_points.append(point)
            elif _corridor_points.size()==1:
                _corridor_points.append(point)
            else:
                _corridor_points[1]=point
        return
    if _corridor_tool in [7,8]:
        if _corridor_error.is_empty():
            _corridor_points.append(Vector2(hit.x,hit.z))
            _set_status("Damga: bırakınca uygula." if _corridor_tool==7 else "Weather: release to apply.")
        return
    if _corridor_tool in [4,5]:
        _collect_corridor(hit)
        return
    if _corridor_tool in [9,10]:
        _stroke_sampler.offer(Vector2(hit.x,hit.z))
    elif _is_basic():
        _offer_basic(Vector2(hit.x,hit.z))

# A bounded first small basic dab may run inside the press event itself.
# This prevents press+release before the next process frame losing the tap.
# Smooth and large basic operations remain asynchronous.
func _pump_first_small_tap() -> void:
    if not _stroke_active or _corridor_tool not in [0,1,2,3] or not is_instance_valid(_active) or _basic_dabs!=0 or _stroke_sampler.pending_count()!=1 or _brush.advanced_busy():
        return
    var spacing := float(_active.get("vertex_spacing"))
    if not is_finite(spacing) or spacing<0.25:
        return
    var side := ceilf(2.0*_corridor_radius/spacing)+2.0
    if side*side>1024.0 or (_corridor_tool==2 and _basic_async_required()):
        return
    _pump_basic()

func _start_stroke(camera: Camera3D, position: Vector2) -> void:
    if _brush.advanced_busy():
        _set_status("Arazi işlemi hesaplanıyor; bitince yeniden dene.")
        return
    _finish_stroke()
    _brush.begin()
    _corridor_tool = _tool_select.selected
    _corridor_radius = float(_radius.value)
    _corridor_power = float(_strength.value)
    _weather_mode_at_press = _weather_mode.selected
    _stamp_at_press = _stamp_preset.selected
    _stamp_angle_at_press = float(_stamp_angle.value)
    _ramp_rise_at_press = float(_ramp_rise.value)
    _ramp_profile_at_press = _ramp_profile.selected
    _ramp_curve_at_press = _ramp_curve.button_pressed
    _stroke_active = true
    if _corridor_tool in [9,10]:
        if not _begin_paint():
            _finish_stroke(false)
            return
    elif _is_basic():
        _begin_basic(true)
    _paint_at(camera,position)
    if _corridor_tool in [9,10]:
        _pump_paint()
    _pump_first_small_tap()

func _trace_ray(origin: Vector3, direction: Vector3) -> Vector3:
    var started := Time.get_ticks_usec() if _drop_active else 0
    var data: Object=_active.get("data")
    var hit: Vector3
    if data!=null and data.has_method("tf_pick_brush"):
        hit=data.call("tf_pick_brush",origin,direction)
    else:
        hit=_active.call("get_intersection",origin,direction,false)
    if _drop_active:
        var elapsed := Time.get_ticks_usec()-started
        _drop_ray_count+=1
        _drop_ray_us+=elapsed
        _drop_ray_max_us=maxi(_drop_ray_max_us,elapsed)
    return hit

func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
    if not _drop_active:
        return _input_body(camera,event)
    var started := Time.get_ticks_usec()
    var result := _input_body(camera,event)
    _drop_input_count+=1
    _drop_input_us+=Time.get_ticks_usec()-started
    return result

# Release guard outside the viewport, for continuous brushes only.
func _input(event: InputEvent) -> void:
    if not _stroke_active or (not _is_basic() and _corridor_tool not in [9,10]):
        return
    if event is InputEventScreenTouch and event.index==_touch_index and (not event.pressed or event.canceled):
        _finish_stroke(true)
        _touch_session=false
        _touch_index=-1
        _multi_touch=false
        _last_touch_ms=Time.get_ticks_msec()
    elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and not _touch_session:
        _finish_stroke(true)

func _notification(what: int) -> void:
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT and _stroke_active:
        _finish_stroke(false)
        _touch_session=false
        _touch_index=-1
        _multi_touch=false

func _input_body(camera: Camera3D, event: InputEvent) -> int:
    if not is_instance_valid(_active) or not _brush_button.button_pressed or _popup.visible:
        return EditorPlugin.AFTER_GUI_INPUT_PASS
    var root := get_editor_interface().get_edited_scene_root()
    if root == null or (root != _active and not root.is_ancestor_of(_active)):
        return EditorPlugin.AFTER_GUI_INPUT_PASS
    if event is InputEventScreenTouch:
        _last_touch_ms = Time.get_ticks_msec()
        if event.canceled:
            if event.index==_touch_index:
                _finish_stroke(false)
                _touch_session=false
                _touch_index=-1
                _multi_touch=false
            return EditorPlugin.AFTER_GUI_INPUT_STOP
        if event.pressed:
            if _touch_index != -1 and event.index != _touch_index:
                _finish_stroke()
                _multi_touch = true
                return EditorPlugin.AFTER_GUI_INPUT_PASS
            if _multi_touch:
                return EditorPlugin.AFTER_GUI_INPUT_PASS
            _touch_index = event.index
            _touch_session = true
            _start_stroke(camera,event.position)
        elif event.index == _touch_index:
            _finish_stroke(not _multi_touch)
            _touch_session = false
            _touch_index = -1
            _multi_touch = false
        else:
            return EditorPlugin.AFTER_GUI_INPUT_PASS
        return EditorPlugin.AFTER_GUI_INPUT_STOP
    if event is InputEventScreenDrag:
        _last_touch_ms = Time.get_ticks_msec()
        if _stroke_active and _touch_session and not _multi_touch and event.index == _touch_index:
            _paint_at(camera,event.position)
            return EditorPlugin.AFTER_GUI_INPUT_STOP
        return EditorPlugin.AFTER_GUI_INPUT_PASS
    # Suppress paired touch-generated mouse events only after a real touch
    # reached this callback; pure mouse-emulated Android streams remain usable.
    if _touch_session or Time.get_ticks_msec()-_last_touch_ms<350:
        if (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT) or event is InputEventMouseMotion:
            return EditorPlugin.AFTER_GUI_INPUT_STOP if not _multi_touch else EditorPlugin.AFTER_GUI_INPUT_PASS
        return EditorPlugin.AFTER_GUI_INPUT_PASS
    if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
        if event.pressed:
            _start_stroke(camera,event.position)
        else:
            _finish_stroke(true)
        return EditorPlugin.AFTER_GUI_INPUT_STOP
    if event is InputEventMouseMotion and _stroke_active:
        if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
            _finish_stroke()
            return EditorPlugin.AFTER_GUI_INPUT_PASS
        _paint_at(camera,event.position)
        return EditorPlugin.AFTER_GUI_INPUT_STOP
    return EditorPlugin.AFTER_GUI_INPUT_PASS

# Paint uses the same newest-only sampler; at most one publication per process.
func _begin_paint() -> bool:
    if not is_instance_valid(_active) or _paint_slot<0 or _corridor_radius>4.0:
        _set_status("Materyal seçip önizle; boyama yarıçapı en fazla 4 m.")
        return false
    var assets: Object=_active.get("assets")
    var material: Object=_active.get("material")
    if assets==null or material==null or _paint_slot>=int(assets.call("get_texture_count")):
        return false
    _paint_slot_at_press=_paint_slot
    _auto_rules_at_press.clear()
    if _corridor_tool==10:
        var lo_h: float=_material_browser.auto_min_h.value
        var hi_h: float=_material_browser.auto_max_h.value
        var lo_s: float=_material_browser.auto_min_slope.value
        var hi_s: float=_material_browser.auto_max_slope.value
        if lo_h>hi_h or lo_s>hi_s:
            _set_status("Otomatik boya: alt sınır üst sınırdan büyük olamaz.")
            return false
        _auto_rules_at_press.append({"slot":_paint_slot_at_press,"min_h":lo_h,"max_h":hi_h,"min_slope":lo_s,"max_slope":hi_s})
        _auto_preserve_at_press=_material_browser.auto_preserve.button_pressed
    _paint_dabs=0
    _paint_stopped=false
    _clear_material_preview()
    material.call("set_shader_param","tf_control_paint_enabled",true)
    material.call("set_shader_param","tf_active_material_count",int(assets.call("get_texture_count")))
    return _paint_history.begin() and _stroke_sampler.begin(maxf(float(_active.get("vertex_spacing")),_corridor_radius*0.2),true)

func _pump_paint() -> void:
    if not _stroke_active or _corridor_tool not in [9,10] or _paint_stopped or not is_instance_valid(_active) or _stroke_sampler.pending_count()==0:
        return
    var start:=_stroke_sampler.live_sweep_start(_corridor_radius)
    var point:=_stroke_sampler.take_next()
    var spacing:=float(_active.get("vertex_spacing"))
    var footprint: Dictionary=PaintFootprint.cells(point,_corridor_radius,spacing,start)
    if not footprint["ok"]:
        footprint=PaintFootprint.cells(point,_corridor_radius,spacing)
    if not footprint["ok"]:
        _paint_stopped=true
        _stroke_sampler.cancel()
        return
    var cells: Array[Vector2i]=[]
    cells.assign(footprint["cells"])
    var delta: Dictionary={}
    if _corridor_tool==10:
        var result:=AutoPaint.plan(_active,cells,_auto_rules_at_press,_auto_preserve_at_press)
        if not result["ok"]:
            _paint_stopped=true
            _stroke_sampler.cancel()
            _set_status("Otomatik boya: geçersiz kural.")
            return
        delta=result["changes"]
    else:
        delta=PaintControl.plan(_active,cells,_paint_slot_at_press)
    if delta.is_empty():
        return
    if not _paint_history.can_record(delta) or not PaintControl.apply(_active,delta):
        _paint_stopped=true
        _stroke_sampler.cancel()
        _set_status("Boyama sınırı veya veri çakışması; bırakıp tekrar başlat.")
        return
    if not _paint_history.record(delta):
        push_error("TerraForge paint history invariant")
        _paint_stopped=true
        _stroke_sampler.cancel()
        return
    _paint_dabs+=1
    _changed_count+=delta.size()

func _paint_undo_redo(reverse: bool) -> void:
    var delta: Dictionary=_paint_history.peek_undo() if reverse else _paint_history.peek_redo()
    if delta.is_empty():
        _set_status("Boyama geçmişi boş.")
        return
    if not PaintControl.apply(_active,delta,reverse):
        _set_status("Boyama geçmişi değişmiş; veri korunuyor.")
        return
    if reverse:
        _paint_history.confirm_undo(delta)
    else:
        _paint_history.confirm_redo(delta)
    _set_status("Boyama geçmişi uygulandı.")

func _set_triplanar(enabled: bool) -> void:
    if not is_instance_valid(_active) or _stroke_active:
        return
    var material: Object=_active.get("material")
    if material!=null:
        material.call("set_shader_param","tf_triplanar_enabled",enabled)

# Inspector operates only on its explicitly inspected terrain, never a stale active node.
func inspector_paint_settings(terrain: Node3D) -> Dictionary:
    if not is_instance_valid(terrain) or not _handles(terrain):
        return {}
    var names: Array[String]=[]
    var assets: Object=terrain.get("assets")
    if assets!=null:
        for i in range(int(assets.call("get_texture_count"))):
            var asset: Object=assets.call("get_texture_asset",i)
            names.append(str(asset.call("get_asset_name")) if asset!=null else "Boş")
    return {"names":names,"slot":_paint_slot if terrain==_active else -1,"radius":_paint_radius,"min_h":_material_browser.auto_min_h.value,"max_h":_material_browser.auto_max_h.value,"min_slope":_material_browser.auto_min_slope.value,"max_slope":_material_browser.auto_max_slope.value,"preserve":_material_browser.auto_preserve.button_pressed}

func inspector_begin_paint(terrain: Node3D,settings: Dictionary) -> String:
    if not is_instance_valid(terrain) or not _handles(terrain) or _brush.advanced_busy() or _stroke_active:
        return "Arazi geçersiz veya fırça işlemi sürüyor."
    var assets: Object=terrain.get("assets")
    var slot:=int(settings.get("slot",-1))
    if assets==null or slot<0 or slot>=int(assets.call("get_texture_count")) or assets.call("get_texture_asset",slot)==null:
        return "Önce geçerli materyal yükle ve seç."
    var lo:=float(settings.get("min_h",-10000.0))
    var hi:=float(settings.get("max_h",10000.0))
    var slo:=float(settings.get("min_slope",0.0))
    var shi:=float(settings.get("max_slope",90.0))
    if not is_finite(lo) or not is_finite(hi) or lo>hi or slo>shi or slo<0.0 or shi>90.0:
        return "Geçersiz yükseklik/eğim aralığı."
    var mat: Object=terrain.get("material")
    if mat==null:
        return "Arazi materyali eksik."
    _set_active(terrain)
    _paint_slot=slot
    _material_browser.auto_min_h.set_value_no_signal(lo)
    _material_browser.auto_max_h.set_value_no_signal(hi)
    _material_browser.auto_min_slope.set_value_no_signal(slo)
    _material_browser.auto_max_slope.set_value_no_signal(shi)
    _material_browser.auto_preserve.set_pressed_no_signal(bool(settings.get("preserve",true)))
    _paint_radius=clampf(float(settings.get("radius",2.0)),0.5,4.0)
    _material_browser.paint_radius.set_value_no_signal(_paint_radius)
    mat.call("set_shader_param","tf_pbr_preview_slot",-1)
    mat.call("set_shader_param","tf_pbr_debug_channel",0)
    var tool:int=10 if bool(settings.get("rule",false)) else 9
    _tool_select.select(tool)
    _on_tool_changed(tool)
    _radius.value=_paint_radius
    _material_popup.hide()
    _popup.hide()
    _toggle_brush(true)
    _set_status("Inspector: boyama hazır; arazide sürükle.")
    return ""

func inspector_open_materials(terrain: Node3D) -> void:
    if is_instance_valid(terrain) and _handles(terrain) and not _brush.advanced_busy():
        _set_active(terrain)
        _show_material_browser()

# Godot Mobile's default editor preview environment enables glow. Avoid its
# shared postprocess blur buffers in the explicitly no-glow TerraForge workspace.
# Do not change project settings or any custom scene environment.
func _bind_workspace_preview_environment() -> void:
    if RenderingServer.get_current_rendering_method()!="mobile":
        return
    var root:=get_editor_interface().get_edited_scene_root()
    if root==null or root.scene_file_path!="res://terraforge_workspace.tscn":
        return
    var world:=root.get_node_or_null("TerraForgePreviewEnvironment") as WorldEnvironment
    if world==null or world.environment==null or world.environment.glow_enabled or world.camera_attributes!=null:
        return
    for i in range(4):
        var view:=get_editor_interface().get_editor_viewport_3d(i)
        if view==null:
            continue
        var camera:=view.get_camera_3d()
        if camera==null:
            continue
        var key:=camera.get_instance_id()
        if not _preview_camera_overrides.has(key):
            _preview_camera_overrides[key]={"camera":weakref(camera),"previous":camera.environment,"bound":world.environment}
        camera.environment=world.environment

func _restore_workspace_preview_environment() -> void:
    for state: Dictionary in _preview_camera_overrides.values():
        var camera: Camera3D=state["camera"].get_ref() as Camera3D
        if is_instance_valid(camera) and camera.environment==state["bound"]:
            camera.environment=state["previous"]
    _preview_camera_overrides.clear()

func inspector_open_source_material(id: String) -> void:
    _show_material_browser()
    _material_browser.select_catalog_id(id)
    _material_browser.tabs.current_tab=1
    _material_browser.refresh_sphere()

# The Inspector calls the same native material slot and brush engine directly.
# It never depends on the material popup being open or its draft controls.
func inspector_material_values(terrain: Node3D,id: String) -> Dictionary:
    if not is_instance_valid(terrain) or not _handles(terrain):
        return {}
    var assets: Object=terrain.get("assets")
    var mat: Object=terrain.get("material")
    if assets==null or mat==null:
        return {}
    for i in range(int(assets.call("get_texture_count"))):
        var asset: Object=assets.call("get_texture_asset",i)
        if asset!=null and str(asset.call("get_asset_name"))=="TF:"+id:
            return {"meters":2.0/maxf(float(asset.call("get_uv_scale")),.001),"normal":float(asset.call("get_normal_depth")),"rough":float(asset.call("get_roughness")),"relief":float(mat.call("get_shader_param","tf_pbr_relief")),"triplanar":bool(mat.call("get_shader_param","tf_triplanar_enabled"))}
    return {}

func inspector_apply_catalog(terrain: Node3D,settings: Dictionary,start: bool) -> Dictionary:
    if not is_instance_valid(terrain) or not _handles(terrain) or _brush.advanced_busy() or _stroke_active:
        return {"ok":false,"message":"Arazi geçersiz veya işlem sürüyor."}
    var relief:=float(settings.get("relief",.035))
    var radius:=float(settings.get("radius",2.0))
    var lo:=float(settings.get("min_h",-10000.0))
    var hi:=float(settings.get("max_h",10000.0))
    var slo:=float(settings.get("min_slope",0.0))
    var shi:=float(settings.get("max_slope",90.0))
    if not is_finite(relief) or relief<0.0 or relief>.20 or not is_finite(radius) or radius<.5 or radius>4.0 or not is_finite(lo) or not is_finite(hi) or not is_finite(slo) or not is_finite(shi) or lo>hi or slo>shi or slo<0.0 or shi>90.0:
        return {"ok":false,"message":"Geçersiz fırça veya yüzey ayarı."}
    _set_active(terrain)
    var result: String=preload("res://addons/terraforge_native/material_slot.gd").apply(terrain,str(settings.get("category","")),str(settings.get("id","")),float(settings.get("meters",2.0)),float(settings.get("normal",1.0)),float(settings.get("rough",0.0)))
    if not result.is_empty():
        return {"ok":false,"message":result}
    var mat: Object=terrain.get("material")
    var slot:=int(mat.call("get_shader_param","tf_pbr_preview_slot"))
    _paint_slot=slot
    _set_material_preview_channel(0,relief)
    _set_triplanar(bool(settings.get("triplanar",false)))
    _material_reload_settings=true
    if start:
        var brush_settings:=settings.duplicate()
        brush_settings["slot"]=slot
        result=inspector_begin_paint(terrain,brush_settings)
        if not result.is_empty():
            return {"ok":false,"message":result}
    else:
        _toggle_brush(false)
    return {"ok":true,"slot":slot,"message":"Boyama hazır; arazide sürükle." if start else "Materyal önizlemesi açık; boya henüz değişmedi."}

func inspector_paint_action(terrain: Node3D,action: String) -> String:
    if not is_instance_valid(terrain) or terrain!=_active or _brush.advanced_busy() or _stroke_active:
        return "Önce işlemi bitir ve ilgili araziyi seç."
    if action=="stop":
        _toggle_brush(false)
        _clear_material_preview()
        _set_status("Boyama durduruldu; kamera hareketi açık.")
    elif action=="undo" or action=="redo":
        _paint_undo_redo(action=="undo")
    elif action=="save":
        _save_active()
    else:
        return "Bilinmeyen işlem."
    return _status.text

func inspector_open_source_for_terrain(terrain: Node3D,id: String) -> void:
    if not is_instance_valid(terrain) or not _handles(terrain) or _brush.advanced_busy() or _stroke_active:
        return
    _set_active(terrain)
    inspector_open_source_material(id)
