
# CI-only injection into disposable package copy; not shipped.
func _ci_editor_brush_smoke() -> void:
    get_editor_interface().open_scene_from_path("res://terraforge_workspace.tscn")
    for frame in range(12):
        await get_tree().process_frame
    var scene := get_editor_interface().get_edited_scene_root()
    if scene == null or scene.scene_file_path != "res://terraforge_workspace.tscn":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: workspace not open")
        get_tree().quit(1)
        return
    var tf_env:=scene.get_node_or_null("TerraForgePreviewEnvironment") as WorldEnvironment
    var tf_sun:=scene.get_node_or_null("TerraForgePreviewSun") as DirectionalLight3D
    if tf_env==null or tf_env.environment==null or tf_env.environment.glow_enabled or tf_env.camera_attributes!=null or tf_sun==null or tf_sun.light_energy<=0.0:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: safe preview lighting")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_SAFE_LIGHT_OK glow=false dof=false explicit_sun=true")
    if OS.get_environment("TF_EDITOR_REOPEN")=="1":
        await _ci_verify_reopened()
        return
    if _tool_select.get_item_text(0)!="Yükselt" or _tool_select.get_item_text(8)!="Aşındır" or _weather_mode.get_item_text(1)!="Su Aşınması" or _tool_select.get_item_text(4)!="Dağ Sırtı" or _tool_help.text.is_empty() or _tool_select.is_item_disabled(6) or _tool_select.is_item_disabled(7):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Turkish labels / tool IDs")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_TR_UI_OK")
    if is_instance_valid(_material_browser.studio.viewport):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: sphere allocated before first open")
        get_tree().quit(1)
        return
    print("TF_SPHERE_LAZY_OK before_terrain=true")
    _bind_workspace_preview_environment()
    var camera_count:=0
    for i in range(4):
        var viewport:=get_editor_interface().get_editor_viewport_3d(i)
        if viewport!=null and viewport.get_camera_3d()!=null:
            if viewport.get_camera_3d().environment!=tf_env.environment:
                push_error("NATIVE_EDITOR_BRUSH_FAIL: workspace camera environment")
                get_tree().quit(1)
                return
            camera_count+=1
    if camera_count==0:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: no editor cameras")
        get_tree().quit(1)
        return
    print("TF_EDITOR_PREVIEW_ENV_OK cameras=",camera_count," glow=false")
    _ci_render_viewports("before_create")
    _create_terrain(4)
    _ci_render_viewports("after_create")
    var picker:=_active.get_node_or_null("MouseViewport") as SubViewport if is_instance_valid(_active) else null
    var expected_picker_size:=Vector2i(2,2) if OS.get_environment("TF_LEGACY_NATIVE_FIXTURE")=="1" else Vector2i(10,10)
    if picker==null or picker.size!=expected_picker_size:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: native picker target size")
        get_tree().quit(1)
        return
    print("TF_NATIVE_PICK_TARGET_OK size=",picker.size," normalized_sample=0.25 legacy_fixture=",OS.get_environment("TF_LEGACY_NATIVE_FIXTURE")=="1")
    for tf_layout_frame in range(4):
        await get_tree().process_frame
        _ci_render_viewports("create_frame_%d"%tf_layout_frame)
    if not is_instance_valid(_active):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: create terrain: " + _status.text)
        get_tree().quit(1)
        return
    var data: Object = _active.get("data")
    if data == null or int(data.call("get_region_count")) != 16:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: native region count")
        get_tree().quit(1)
        return
    # P1.9.3: actual release path; exact seam, cancellation and history.
    for preset in range(3):
        var stamp_center:=Vector2(128,48)
        var stamp_plan: Dictionary=data.call("tf_plan_stamp",stamp_center,3.0,2.0,preset)
        if not str(stamp_plan["error"]).is_empty() or stamp_plan["changes"].is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: stamp plan")
            get_tree().quit(1)
            return
        var stamp_keys: Dictionary=stamp_plan["changes"]
        var expected_sign:=1.0 if preset==0 else -1.0
        if not stamp_keys.has(Vector2i(512,192)) or not stamp_keys.has(Vector2i(511,192)) or absf(float(stamp_keys[Vector2i(512,192)])-expected_sign*2.0)>0.000001 or stamp_keys.has(Vector2i(524,192)):
            push_error("NATIVE_EDITOR_BRUSH_FAIL: stamp shape or seam")
            get_tree().quit(1)
            return
        _brush.begin()
        _corridor_tool=7
        _corridor_radius=3.0
        _corridor_power=2.0
        _stamp_at_press=preset
        _corridor_points.assign([stamp_center])
        _stroke_active=true
        _finish_stroke(false)
        if float(data.call("get_height",Vector3(128,0,48)))!=0.0:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: stamp cancel")
            get_tree().quit(1)
            return
        _brush.begin()
        _corridor_tool=7
        _corridor_radius=3.0
        _corridor_power=2.0
        _stamp_at_press=preset
        _corridor_points.assign([stamp_center])
        _stroke_active=true
        _finish_stroke(true)
        if float(data.call("get_height",Vector3(128,0,48)))!=expected_sign*2.0 or _brush.undo()!="Native undo applied." or float(data.call("get_height",Vector3(128,0,48)))!=0.0 or _brush.redo()!="Native redo applied." or float(data.call("get_height",Vector3(128,0,48)))!=expected_sign*2.0 or _brush.undo()!="Native undo applied.":
            push_error("NATIVE_EDITOR_BRUSH_FAIL: stamp commit/undo/redo")
            get_tree().quit(1)
            return
        print("NATIVE_EDITOR_STAMP_OK preset=",preset," samples=",stamp_keys.size()," exact=true")
    var invalid_stamp: Dictionary=data.call("tf_plan_stamp",Vector2(128,48),8.0,2.0,0)
    if str(invalid_stamp["error"]).is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: stamp bound")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_STAMP_BOUND_OK")
    var h0: Dictionary=data.call("tf_plan_stamp",Vector2(128,48),3.0,2.0,2,0.0)
    var h90: Dictionary=data.call("tf_plan_stamp",Vector2(128,48),3.0,2.0,2,90.0)
    var h45: Dictionary=data.call("tf_plan_stamp",Vector2(128,48),3.0,2.0,2,45.0)
    var origin:=Vector2i(512,192)
    if not str(h0["error"]).is_empty() or not str(h90["error"]).is_empty() or not str(h45["error"]).is_empty() or h0["changes"].size()!=h90["changes"].size() or h45["changes"].is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: rotation plan")
        get_tree().quit(1)
        return
    for k: Vector2i in h0["changes"]:
        var delta:=k-origin
        var rotated:=origin+Vector2i(-delta.y,delta.x)
        if not h90["changes"].has(rotated) or h90["changes"][rotated]!=h0["changes"][k]:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: 90 degree exact rotation")
            get_tree().quit(1)
            return
    var crater: Dictionary=data.call("tf_plan_stamp",Vector2(128,48),3.0,2.0,3)
    if not str(crater["error"]).is_empty() or float(crater["changes"].get(origin,0.0))!=-2.0 or float(crater["changes"].get(origin+Vector2i(9,0),0.0))<=0.0 or crater["changes"].has(origin+Vector2i(12,0)):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: crater center/berm/perimeter")
        get_tree().quit(1)
        return
    _brush.begin()
    _corridor_tool=7
    _corridor_radius=3.0
    _corridor_power=2.0
    _stamp_at_press=2
    _stamp_angle_at_press=90.0
    _corridor_points.assign([Vector2(128,48)])
    _stroke_active=true
    _finish_stroke(true)
    if float(data.call("get_height",Vector3(128,0,50)))>=0.0 or float(data.call("get_height",Vector3(130,0,48)))!=0.0 or _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: rotated release/undo")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_STAMP_SHAPES_OK rotated90_exact=true crater_berm=true samples45=",h45["changes"].size())
    # Ramp: centerline, shoulder, boundary, cross-region and release/undo.
    var ramp_a:=Vector2(124,48)
    var ramp_b:=Vector2(132,48)
    var ramp_plan: Dictionary=data.call("tf_plan_ramp",ramp_a,ramp_b,2.0,4.0)
    if not str(ramp_plan["error"]).is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: ramp plan")
        get_tree().quit(1)
        return
    var ramp_keys: Dictionary=ramp_plan["changes"]
    if float(ramp_keys.get(Vector2i(512,192),0.0))!=2.0 or float(ramp_keys.get(Vector2i(528,192),0.0))!=4.0 or float(ramp_keys.get(Vector2i(512,196),0.0))!=1.0 or ramp_keys.has(Vector2i(512,200)):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: ramp geometry")
        get_tree().quit(1)
        return
    _brush.begin()
    _corridor_tool=6
    _corridor_radius=2.0
    _ramp_rise_at_press=4.0
    _corridor_points.assign([ramp_a,ramp_b])
    _stroke_active=true
    _finish_stroke(false)
    if float(data.call("get_height",Vector3(128,0,48)))!=0.0:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: ramp cancel")
        get_tree().quit(1)
        return
    _brush.begin()
    _corridor_tool=6
    _corridor_radius=2.0
    _ramp_rise_at_press=4.0
    _corridor_points.assign([ramp_a,ramp_b])
    _stroke_active=true
    _finish_stroke(true)
    if float(data.call("get_height",Vector3(128,0,48)))!=2.0 or float(data.call("get_height",Vector3(132,0,48)))!=4.0 or _brush.undo()!="Native undo applied." or float(data.call("get_height",Vector3(128,0,48)))!=0.0 or _brush.redo()!="Native redo applied." or _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: ramp history")
        get_tree().quit(1)
        return
    var ramp_bad: Dictionary=data.call("tf_plan_ramp",ramp_a,ramp_a+Vector2(30,0),2.0,4.0)
    if str(ramp_bad["error"]).is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: ramp bound")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_RAMP_OK samples=",ramp_keys.size()," center=2 shoulder=1 end=4")
    # Signed profiles across the same seam: exact Float32 quarter/center/end,
    # shoulder mask, default parity, one release and undo/redo per profile.
    var explicit_linear: Dictionary=data.call("tf_plan_ramp",ramp_a,ramp_b,2.0,4.0,0)
    if explicit_linear["changes"]!=ramp_keys or _ramp_profile.item_count!=4:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: regional linear parity / UI")
        get_tree().quit(1)
        return
    var quarter_values: Array[float]=[0.625,0.0,2.0]
    var center_values: Array[float]=[2.0,2.0,4.0]
    for regional_mode in range(1,4):
        for regional_sign: float in [1.0,-1.0]:
            var regional_plan: Dictionary=data.call("tf_plan_ramp",ramp_a,ramp_b,2.0,4.0*regional_sign,regional_mode)
            var regional_keys: Dictionary=regional_plan.get("changes",{})
            if not str(regional_plan["error"]).is_empty() or float(regional_keys.get(Vector2i(504,192),0.0))!=quarter_values[regional_mode-1]*regional_sign or float(regional_keys.get(Vector2i(512,192),0.0))!=center_values[regional_mode-1]*regional_sign or float(regional_keys.get(Vector2i(528,192),0.0))!=4.0*regional_sign or regional_keys.has(Vector2i(512,200)):
                push_error("NATIVE_EDITOR_BRUSH_FAIL: regional geometry")
                get_tree().quit(1)
                return
            _brush.begin()
            _corridor_tool=6
            _corridor_radius=2.0
            _ramp_rise_at_press=4.0*regional_sign
            _ramp_profile_at_press=regional_mode
            _corridor_points.assign([ramp_a,ramp_b])
            _stroke_active=true
            _finish_stroke(true)
            if float(data.call("get_height",Vector3(128,0,48)))!=center_values[regional_mode-1]*regional_sign or _brush.undo()!="Native undo applied." or float(data.call("get_height",Vector3(128,0,48)))!=0.0 or _brush.redo()!="Native redo applied." or float(data.call("get_height",Vector3(128,0,48)))!=center_values[regional_mode-1]*regional_sign or _brush.undo()!="Native undo applied.":
                push_error("NATIVE_EDITOR_BRUSH_FAIL: regional history")
                get_tree().quit(1)
                return
            print("NATIVE_EDITOR_REGIONAL_PROFILE_OK mode=",regional_mode," sign=",regional_sign," cells=",regional_keys.size())
    _ramp_profile_at_press=0
    var curved_path:=PackedVector2Array([Vector2(124,48),Vector2(132,48),Vector2(132,56)])
    var curved_plan: Dictionary=data.call("tf_plan_curved",curved_path,2.0,8.0,0)
    var curved_keys: Dictionary=curved_plan.get("changes",{})
    var bad_curve: Dictionary=data.call("tf_plan_curved",PackedVector2Array([Vector2(124,48),Vector2(132,56),Vector2(124,56),Vector2(132,48)]),2.0,8.0,0)
    if not str(curved_plan["error"]).is_empty() or float(curved_keys.get(Vector2i(528,192),0.0))!=4.0 or float(curved_keys.get(Vector2i(528,224),0.0))!=8.0 or curved_keys.has(Vector2i(512,208)) or str(bad_curve["error"]).is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: curved topology")
        get_tree().quit(1)
        return
    var straight_curve: Dictionary=data.call("tf_plan_curved",PackedVector2Array([ramp_a,ramp_b]),2.0,4.0,0)
    if straight_curve["changes"]!=ramp_keys:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: curved straight parity")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_CURVED_OK cells=",curved_keys.size()," straight_exact=true crossing_rejected=true")
    _brush.begin()
    _corridor_tool=6
    _corridor_radius=2.0
    _ramp_rise_at_press=8.0
    _ramp_profile_at_press=0
    _ramp_curve_at_press=true
    _corridor_points.assign([Vector2(124,48),Vector2(132,48),Vector2(132,56)])
    _stroke_active=true
    _finish_stroke(false)
    if float(data.call("get_height",Vector3(132,0,48)))!=0.0:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: curved cancel")
        get_tree().quit(1)
        return
    _brush.begin()
    _corridor_tool=6
    _corridor_radius=2.0
    _ramp_rise_at_press=8.0
    _ramp_curve_at_press=true
    _corridor_points.assign([Vector2(124,48),Vector2(132,48),Vector2(132,56)])
    _stroke_active=true
    _finish_stroke(true)
    _ramp_curve_at_press=false
    if float(data.call("get_height",Vector3(132,0,48)))!=4.0 or float(data.call("get_height",Vector3(132,0,56)))!=8.0 or _brush.undo()!="Native undo applied." or float(data.call("get_height",Vector3(132,0,48)))!=0.0 or _brush.redo()!="Native redo applied." or float(data.call("get_height",Vector3(132,0,56)))!=8.0 or _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: curved history")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_CURVED_UI_OK cancel=true undo=true redo=true")
    if not is_instance_valid(_material_browser) or _material_browser.categories.size()!=6:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: material categories")
        get_tree().quit(1)
        return
    _material_browser.select_category(5)
    _material_browser.select_material(1)
    if _material_browser.selected_id()!="sparse_grass" or _material_browser.preview.texture==null or _material_browser.preview.texture.get_size()!=Vector2(128,128):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: material selection")
        get_tree().quit(1)
        return
    _material_browser.select_category(2)
    if _material_browser.selected_id()!="damp_beach_sand":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: category isolation")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_MATERIAL_BROWSER_OK categories=6 selection=true lazy_preview=true packaged_preview=true")
    var slot_result: String=preload("res://addons/terraforge_native/material_slot.gd").apply(_active,"coast","damp_beach_sand",2.0,0.8,-0.1)
    var native_assets: Object=_active.get("assets")
    var native_material: Object=_active.get("material")
    if not slot_result.is_empty() or int(native_assets.call("get_texture_count"))!=1 or int(native_material.call("get_shader_param","tf_pbr_preview_slot"))!=0:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: material slot "+slot_result)
        get_tree().quit(1)
        return
    var slot_asset: Object=native_assets.call("get_texture_asset",0)
    if not is_equal_approx(float(slot_asset.call("get_uv_scale")),1.0) or not is_equal_approx(float(slot_asset.call("get_normal_depth")),0.8):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: material settings")
        get_tree().quit(1)
        return
    for tf_channel in range(5):
        _set_material_preview_channel(tf_channel,0.015)
        if int(native_material.call("get_shader_param","tf_pbr_debug_channel"))!=tf_channel:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: PBR channel setting")
            get_tree().quit(1)
            return
        for tf_frame in range(3):
            await get_tree().process_frame
    print("NATIVE_EDITOR_PBR_CHANNELS_OK modes=5 frames=15 relief=true")
    _material_browser.select_catalog_id("damp_beach_sand")
    if _material_browser.tabs.get_tab_count()!=3 or _material_browser.popup_dimensions(Vector2i(826,381))!=Vector2i(814,369) or _material_browser.popup_dimensions(Vector2i(381,826))!=Vector2i(369,814) or absf(_material_browser.depth_box.value-.8)>.001 or absf(_material_browser.rough_box.value+.1)>.001 or _find_catalog_asset()!=slot_asset:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: responsive material layout or loaded slot settings")
        get_tree().quit(1)
        return
    _material_browser.paint_radius.value=2.0
    if not _start_material_paint(false) or _tool_select.selected!=9 or not _brush_button.button_pressed or _radius.max_value!=4.0 or _radius.value!=2.0 or _strength.editable or int(native_material.call("get_shader_param","tf_pbr_preview_slot"))!=-1:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: direct paint start")
        get_tree().quit(1)
        return
    _toggle_brush(false)
    _tool_select.select(0)
    _on_tool_changed(0)
    if _radius.max_value!=36.0 or not _strength.editable:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: restore sculpt settings")
        get_tree().quit(1)
        return
    if not _apply_material_preview("coast","damp_beach_sand",2.0,.8,-.1):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: restore preview")
        get_tree().quit(1)
        return
    var inspector_data: Dictionary=inspector_paint_settings(_active)
    if inspector_data.get("names",[]).size()!=int(native_assets.call("get_texture_count")):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: inspector slots")
        get_tree().quit(1)
        return
    var inspector_bad: String=inspector_begin_paint(_active,{"slot":0,"rule":true,"min_h":10.0,"max_h":-10.0})
    if inspector_bad.is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: inspector invalid rule accepted")
        get_tree().quit(1)
        return
    var inspector_result: String=inspector_begin_paint(_active,{"slot":0,"radius":3.0,"rule":true,"min_h":-20.0,"max_h":80.0,"min_slope":10.0,"max_slope":60.0,"preserve":false})
    if not inspector_result.is_empty() or _tool_select.selected!=10 or not _brush_button.button_pressed or _radius.value!=3.0 or _material_browser.auto_min_h.value!=-20.0 or _material_browser.auto_max_slope.value!=60.0 or _material_browser.auto_preserve.button_pressed:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: inspector paint bridge")
        get_tree().quit(1)
        return
    _toggle_brush(false)
    _tool_select.select(0)
    _on_tool_changed(0)
    _material_browser.auto_min_h.set_value_no_signal(-10000.0)
    _material_browser.auto_max_h.set_value_no_signal(10000.0)
    _material_browser.auto_min_slope.set_value_no_signal(0.0)
    _material_browser.auto_max_slope.set_value_no_signal(90.0)
    _material_browser.auto_preserve.set_pressed_no_signal(true)
    _paint_radius=2.0
    if not _apply_material_preview("coast","damp_beach_sand",2.0,.8,-.1):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: inspector restore preview")
        get_tree().quit(1)
        return
    # Exercise actual Inspector controls, not merely the bridge method.
    var tf_inspector_panel: VBoxContainer=_paint_inspector.build_panel(_active)
    if tf_inspector_panel==null:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Inspector panel creation")
        get_tree().quit(1)
        return
    var tf_slots:=tf_inspector_panel.get_node("ActiveMaterial") as OptionButton
    tf_slots.select(1)
    tf_slots.item_selected.emit(1)
    var tf_radius:=tf_inspector_panel.get_node("PaintRadius") as SpinBox
    tf_radius.value=3.0
    var tf_start:=tf_inspector_panel.get_node("StartPaint") as Button
    tf_start.pressed.emit()
    if _tool_select.selected!=9 or not _brush_button.button_pressed or _paint_slot!=0 or _radius.value!=3.0 or _material_popup.visible or int(native_assets.call("get_texture_count"))!=1:
        tf_inspector_panel.free()
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Inspector UI start")
        get_tree().quit(1)
        return
    var tf_stop:=tf_inspector_panel.get_node("StopPaint") as Button
    tf_stop.pressed.emit()
    if _brush_button.button_pressed or int(native_material.call("get_shader_param","tf_pbr_preview_slot"))!=-1 or _touch_session or _stroke_active:
        print("TF_INSPECTOR_STOP_STATE pressed=",_brush_button.button_pressed," slot=",native_material.call("get_shader_param","tf_pbr_preview_slot")," touch=",_touch_session," stroke=",_stroke_active)
        tf_inspector_panel.free()
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Inspector UI stop")
        get_tree().quit(1)
        return
    tf_inspector_panel.free()
    _tool_select.select(0)
    _on_tool_changed(0)
    _paint_radius=2.0
    if not _apply_material_preview("coast","damp_beach_sand",2.0,.8,-.1):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Inspector UI restore")
        get_tree().quit(1)
        return
    print("TF_INSPECTOR_FULL_PAINT_OK actual_buttons=true popup_required=false")
    print("NATIVE_EDITOR_INSPECTOR_PAINT_OK rule_reject=true radius=true native_slot=true")
    print("NATIVE_EDITOR_MATERIAL_WORKSPACE_OK tabs=3 landscape=true portrait=true slot_sync=true direct_paint=true sculpt_restore=true inspector_target=true")
    # Actual popup sizing/layout, not only the pure dimension helper.
    _show_material_browser()
    for frame in range(3):
        await RenderingServer.frame_post_draw
    var tf_screen: Vector2i=get_editor_interface().get_base_control().get_window().size
    print("TF_MATERIAL_LAYOUT popup=",_material_popup.size," screen=",tf_screen," browser=",_material_browser.size," tabs=",_material_browser.tabs.size," sphere=",_material_browser.studio.display.size," min=",_material_browser.get_combined_minimum_size()," visible=",_material_popup.visible)
    if not _material_popup.visible or _material_popup.size.x>tf_screen.x or _material_popup.size.y>tf_screen.y or _material_browser.tabs.size.y<=0:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: material popup actual bounds")
        get_tree().quit(1)
        return
    if _material_browser.studio.display.size.x<100.0 or _material_browser.studio.display.size.y<100.0 or not _material_browser.footer.visible or not _material_browser.footer.get_global_rect().end.y<=_material_browser.get_global_rect().end.y+1.0:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: material preview or action footer clipped")
        get_tree().quit(1)
        return
    var tf_ui_dir:=OS.get_environment("TF_MATERIAL_UI_DIR")
    if not tf_ui_dir.is_empty():
        DirAccess.make_dir_recursive_absolute(tf_ui_dir)
    for tf_tab in range(3):
        _material_browser.tabs.current_tab=tf_tab
        for frame in range(3):
            await RenderingServer.frame_post_draw
        if not tf_ui_dir.is_empty():
            var tf_ui_img:=_material_popup.get_texture().get_image()
            if tf_ui_img!=null and not tf_ui_img.is_empty():
                tf_ui_img.save_png(tf_ui_dir.path_join("material_tab_%d.png"%tf_tab))
    _material_browser.tabs.current_tab=0
    _material_popup.hide()
    print("NATIVE_EDITOR_MATERIAL_POPUP_OK size=",_material_popup.size," screen=",tf_screen)
    if not _source_inspector._can_handle(slot_asset):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: source inspector resource")
        get_tree().quit(1)
        return
    var source_folder: String=_source_inspector._folder("damp_beach_sand")
    if not source_folder.is_empty():
        for kind: String in ["albedo","normal","roughness","height","ao"]:
            var source_image: Image=_source_inspector.source_image(source_folder,kind)
            if source_image==null or source_image.get_format()!=Image.FORMAT_RGB8 or source_image.get_size()!=Vector2i(128,128):
                push_error("NATIVE_EDITOR_BRUSH_FAIL: opaque source preview "+kind)
                get_tree().quit(1)
                return
        print("TF_SOURCE_INSPECTOR_OK original_maps=5 opaque=true")
    if not await _ci_material_sphere(_active,native_material,native_assets):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: isolated sphere")
        get_tree().quit(1)
        return



    _material_browser.triplanar_box.button_pressed=true
    if bool(native_material.call("get_shader_param","tf_triplanar_enabled")):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: triplanar draft mutated terrain")
        get_tree().quit(1)
        return
    _set_triplanar(true)
    if not bool(native_material.call("get_shader_param","tf_triplanar_enabled")):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: triplanar commit")
        get_tree().quit(1)
        return
    _material_browser.triplanar_box.button_pressed=false
    _set_triplanar(false)
    print("NATIVE_EDITOR_TRIPLANAR_UI_OK")
    if not await _ci_pbr_skip_pixels(_active,native_material):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: exact PBR skip pixel parity")
        get_tree().quit(1)
        return

    if not await _ci_triplanar_pixels(_active,native_material):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: triplanar pixel parity")
        get_tree().quit(1)
        return

    # Exercise real frames with the native arrays visible before clearing.
    for frame in range(8):
        await get_tree().process_frame
    _clear_material_preview()
    if int(native_material.call("get_shader_param","tf_pbr_preview_slot"))!=-1:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: material preview clear")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_PBR_SLOT_OK native=true settings=true clear=true")
    var tf_paint_paint:=preload("res://addons/terraforge_native/control_paint.gd")
    var tf_paint_cells: Array[Vector2i]=[Vector2i(511,192),Vector2i(512,192),Vector2i(513,192)]
    var tf_paint_positions: Array[Vector3]=[Vector3(127.75,0,48),Vector3(128,0,48),Vector3(128.25,0,48)]
    var tf_paint_original_words: Array[int]=[]
    var tf_paint_original_heights: Array[float]=[]
    for p: Vector3 in tf_paint_positions:
        tf_paint_original_words.append(int(data.call("get_control",p)))
        tf_paint_original_heights.append(float(data.call("get_height",p)))
    # Set known unrelated navigation/rotation bits, mark third as hole.
    data.call("set_control",tf_paint_positions[0],1|2|(3<<10))
    data.call("set_control",tf_paint_positions[1],1|2|(5<<7))
    data.call("set_control",tf_paint_positions[2],1|4)
    var tf_paint_plan: Dictionary=tf_paint_paint.plan(_active,tf_paint_cells,0)
    var tf_dirty_before: RID=data.call("get_control_maps_rid")
    var tf_dirty_started:=Time.get_ticks_usec()

    if tf_paint_plan.size()!=2 or not tf_paint_paint.apply(_active,tf_paint_plan) or int(data.call("get_control",tf_paint_positions[0]))!=(2|(3<<10)) or int(data.call("get_control",tf_paint_positions[1]))!=(2|(5<<7)) or int(data.call("get_control",tf_paint_positions[2]))!=5 or tf_paint_paint.apply(_active,tf_paint_plan) or not tf_paint_paint.apply(_active,tf_paint_plan,true) or not tf_paint_paint.apply(_active,tf_paint_plan):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: control tf_paint_paint exact seam/history")
        get_tree().quit(1)
        return
    var tf_dirty_elapsed:=Time.get_ticks_usec()-tf_dirty_started
    var tf_dirty_after: RID=data.call("get_control_maps_rid")
    if not tf_dirty_before.is_valid() or tf_dirty_before!=tf_dirty_after:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: dirty control RID replaced")
        get_tree().quit(1)
        return
    for tf_dirty_pos: Vector3 in [tf_paint_positions[0],tf_paint_positions[1]]:
        var tf_dirty_id:=int(data.call("get_region_idp",tf_dirty_pos))
        var tf_dirty_region: Object=data.call("get_regionp",tf_dirty_pos)
        var tf_dirty_cpu: Image=tf_dirty_region.call("get_control_map")
        var tf_dirty_gpu:=RenderingServer.texture_2d_layer_get(tf_dirty_after,tf_dirty_id)
        if tf_dirty_gpu==null or tf_dirty_gpu.get_data()!=tf_dirty_cpu.get_data():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: dirty control exact GPU readback")
            get_tree().quit(1)
            return
    print("NATIVE_EDITOR_CONTROL_DIRTY_OK rid_stable=true gpu_exact=true touched=2 total=16 history_wall_us=",tf_dirty_elapsed)
    if not tf_paint_paint.apply(_active,tf_paint_plan,true):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: control tf_paint_paint final undo")
        get_tree().quit(1)
        return
    for i in range(tf_paint_positions.size()):
        data.call("set_control",tf_paint_positions[i],tf_paint_original_words[i])
        if float(data.call("get_height",tf_paint_positions[i]))!=tf_paint_original_heights[i]:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: control tf_paint_paint changed height")
            get_tree().quit(1)
            return
    data.call("update_maps",1,true,false)
    print("NATIVE_EDITOR_CONTROL_PAINT_OK seam=true stale_rejected=true undo=true redo=true flags=true height_unchanged=true")
    # Exercise manual control sampling with active slot 0; no preview override.
    var tf_surface_material: Object=_active.get("material")
    if int(tf_surface_material.call("get_shader_param","tf_active_material_count"))!=1:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: surface active count")
        get_tree().quit(1)
        return
    tf_surface_material.call("set_shader_param","tf_control_paint_enabled",true)
    var tf_surface_point:=Vector3(64,0,64)
    var tf_surface_original:=int(data.call("get_control",tf_surface_point))
    var tf_surface_cells: Array[Vector2i]=[Vector2i(256,256)]
    var tf_surface_plan: Dictionary=preload("res://addons/terraforge_native/control_paint.gd").plan(_active,tf_surface_cells,0)
    if tf_surface_plan.is_empty() or not preload("res://addons/terraforge_native/control_paint.gd").apply(_active,tf_surface_plan):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: surface manual setup")
        get_tree().quit(1)
        return
    for tf_surface_frame in range(8):
        await get_tree().process_frame
    if bool(data.call("get_control_auto",tf_surface_point)) or int(tf_surface_material.call("get_shader_param","tf_pbr_preview_slot"))!=-1:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: surface manual state")
        get_tree().quit(1)
        return
    data.call("set_control",tf_surface_point,tf_surface_original)
    data.call("update_maps",1,true,false)
    tf_surface_material.call("set_shader_param","tf_control_paint_enabled",false)
    print("NATIVE_EDITOR_CONTROL_SURFACE_OK manual=true preview_off=true active_count=1 frames=8")
    # Actual plugin paint pump/release path; no simulated physical touch hardware.
    _paint_slot=0
    _tool_select.select(9)
    _corridor_tool=9
    _corridor_radius=1.0
    _stroke_active=true
    var tf_live_position:=Vector3(64,0,64)
    var tf_live_before:=int(data.call("get_control",tf_live_position))
    if not _begin_paint():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: live paint begin")
        get_tree().quit(1)
        return
    _stroke_sampler.offer(Vector2(64,64))
    _pump_paint()
    _stroke_sampler.offer(Vector2(68,64))
    _stroke_sampler.offer(Vector2(64,68))
    _pump_paint()
    var tf_late_point:=Vector3(80,0,80)
    var tf_late_before:=int(data.call("get_control",tf_late_point))
    _stroke_sampler.offer(Vector2(80,80))
    _finish_stroke(true)
    _pump_paint()
    if bool(data.call("get_control_auto",tf_live_position)) or int(data.call("get_control",tf_late_point))!=tf_late_before or _stroke_sampler.pending_count()!=0 or _paint_dabs!=2:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: live paint release or latest target")
        get_tree().quit(1)
        return
    _paint_undo_redo(true)
    if int(data.call("get_control",tf_live_position))!=tf_live_before:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: live paint undo")
        get_tree().quit(1)
        return
    _paint_undo_redo(false)
    if bool(data.call("get_control_auto",tf_live_position)):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: live paint redo")
        get_tree().quit(1)
        return
    _paint_undo_redo(true)
    tf_surface_material.call("set_shader_param","tf_control_paint_enabled",false)
    _tool_select.select(0)
    print("NATIVE_EDITOR_PAINT_LIVE_OK dabs=2 release=true undo=true redo=true latest=true")




    var invalid_profile: Dictionary=data.call("tf_plan_ramp",ramp_a,ramp_b,2.0,4.0,4)
    if str(invalid_profile["error"]).is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: regional invalid profile")
        get_tree().quit(1)
        return
    var center := Vector3(64,0,64)
    var hit: Vector3 = _active.call("get_intersection",center+Vector3.UP*20.0,Vector3.DOWN,false)
    if not hit.is_finite() or hit.distance_to(center)>0.01:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: intersection")
        get_tree().quit(1)
        return
    get_editor_interface().get_selection().clear()
    _toggle_brush(true)
    _brush.begin()
    var error := _brush.dab(hit,0,8.0,3.0)
    _brush.end()
    var height := float(data.call("get_height",center))
    if not error.is_empty() or _brush.last_changed_cells<=0 or absf(height-3.0)>0.00001:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: " + error + " height=" + str(height))
        get_tree().quit(1)
        return
    var changed := _brush.last_changed_cells
    if _brush.undo()!="Native undo applied." or not is_zero_approx(float(data.call("get_height",center))):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: undo")
        get_tree().quit(1)
        return
    if _brush.redo()!="Native redo applied." or absf(float(data.call("get_height",center))-3.0)>0.00001:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: redo")
        get_tree().quit(1)
        return
    _brush.begin()
    var large_error := _brush.dab(Vector3(64,3,64),0,29.5,9.25)
    _brush.end()
    if not large_error.is_empty() or _brush.last_changed_cells<43000 or absf(float(data.call("get_height",center))-12.25)>0.00001:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: large 29.5m dab: "+large_error)
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_LARGE_BRUSH_OK radius=29.5 changed=",_brush.last_changed_cells)
    _brush.begin()
    large_error = _brush.dab(Vector3(64,12.25,64),0,36.0,1.0)
    _brush.end()
    if not large_error.is_empty() or _brush.last_changed_cells<64000 or absf(float(data.call("get_height",center))-13.25)>0.00001:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: 36m dab: "+large_error)
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_LARGE_BRUSH_OK radius=36 changed=",_brush.last_changed_cells)
    _toggle_brush(false)
    print("NATIVE_EDITOR_BRUSH_OK regions=16 radius=8 power=3 changed=",changed," height=",height)
    # Test actual panel save with a region boundary and a far-region sentinel.
    _brush.begin()
    var boundary_error := _brush.dab(Vector3(128,0,64),0,8.0,2.0)
    _brush.end()
    _brush.begin()
    var far_error := _brush.dab(Vector3(448,0,448),0,8.0,7.0)
    _brush.end()
    if not boundary_error.is_empty() or not far_error.is_empty() or absf(float(data.call("get_height",Vector3(128,0,64)))-2.0)>0.00001 or float(data.call("get_height",Vector3(127.75,0,64)))<=0.0:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: boundary or far edit")
        get_tree().quit(1)
        return
    # Ridge/Valley uses the same panel gesture commit path; cross-region path.
    var path: Array[Vector2] = [Vector2(120,96),Vector2(136,96)]
    var ridge_pos := Vector3(128,0,96)
    var prior := float(data.call("get_height",ridge_pos))
    _tool_select.select(4)
    _corridor_tool=4
    _corridor_radius=6.0
    _corridor_power=5.0
    _corridor_points.assign(path)
    _stroke_active=true
    _finish_stroke(true)
    if not _brush.corridor_busy() or float(data.call("get_height",ridge_pos))!=prior:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: async corridor dispatch")
        get_tree().quit(1)
        return
    var ridge_deadline := Time.get_ticks_msec()+10000
    while _brush.corridor_busy() and Time.get_ticks_msec()<ridge_deadline:
        await get_tree().process_frame
    if _brush.corridor_busy():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: async ridge timeout")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_ASYNC_CORRIDOR_OK tool=4 worker_us=",_brush.last_corridor_worker_us," commit_us=",_brush.last_corridor_commit_us)
    var ridge_height := float(data.call("get_height",ridge_pos))
    if ridge_height<=prior or _brush.last_changed_cells<=0 or _brush.undo()!="Native undo applied." or float(data.call("get_height",ridge_pos))!=prior:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Ridge corridor")
        get_tree().quit(1)
        return
    var valley_error := _brush.start_corridor(path,5,6.0,5.0)
    var valley_deadline := Time.get_ticks_msec()+10000
    while _brush.corridor_busy() and Time.get_ticks_msec()<valley_deadline:
        await get_tree().process_frame
    if not valley_error.is_empty() or _brush.corridor_busy() or float(data.call("get_height",ridge_pos))>=prior or _brush.undo()!="Native undo applied." or float(data.call("get_height",ridge_pos))!=prior:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Valley corridor "+valley_error)
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_ASYNC_CORRIDOR_OK tool=5 worker_us=",_brush.last_corridor_worker_us," commit_us=",_brush.last_corridor_commit_us)
    if not _brush.start_corridor(path,4,6.0,5.0).is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: corridor cancel setup")
        get_tree().quit(1)
        return
    if _brush.start_weather(Vector2(128,96),4.0,2.0,0).is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: advanced mutual exclusion")
        get_tree().quit(1)
        return
    _brush.cancel_advanced()
    var corridor_cancel_deadline := Time.get_ticks_msec()+10000
    while _brush.corridor_busy() and Time.get_ticks_msec()<corridor_cancel_deadline:
        await get_tree().process_frame
    if _brush.advanced_busy() or float(data.call("get_height",ridge_pos))!=prior:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: cancelled corridor wrote")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_ASYNC_CORRIDOR_CANCEL_OK")
    print("NATIVE_EDITOR_RIDGE_VALLEY_OK signed=true undo=true")
    # One steep peak across region seam; each process is independently undoable.
    var weather_center := Vector3(128,0,112)
    _brush.begin()
    var peak_error := _brush.dab(weather_center,0,1.0,8.0)
    _brush.end()
    var peak := float(data.call("get_height",weather_center))
    if not peak_error.is_empty() or peak<7.9:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Weather peak")
        get_tree().quit(1)
        return
    for mode in [0,1]:
        _tool_select.select(8)
        _on_tool_changed(8)
        _weather_mode.select(mode)
        _weather_mode_at_press=mode
        _corridor_tool=8
        _corridor_radius=4.0
        _corridor_power=2.0
        _corridor_points.assign([Vector2(128,112)])
        _stroke_active=true
        _finish_stroke(true)
        if not _brush.weather_busy() or float(data.call("get_height",weather_center))!=peak:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: async weather dispatch")
            get_tree().quit(1)
            return
        var deadline := Time.get_ticks_msec()+10000
        while _brush.weather_busy() and Time.get_ticks_msec()<deadline:
            await get_tree().process_frame
        if _brush.weather_busy():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: async weather timeout")
            get_tree().quit(1)
            return
        print("NATIVE_EDITOR_ASYNC_WEATHER_OK mode=",mode," capture_us=",_brush.last_weather_capture_us," worker_us=",_brush.last_weather_worker_us," commit_us=",_brush.last_weather_commit_us)
        var changed_peak := float(data.call("get_height",weather_center))
        var count := _brush.last_changed_cells
        var mass := _brush.last_weather_mass_error
        var moved := _brush.last_weather_moved
        if count<=0 or changed_peak>=peak or moved<=0.0 or absf(mass)>0.001 or _brush.undo()!="Native undo applied." or float(data.call("get_height",weather_center))!=peak:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: Weather mode "+str(mode)+" "+_last_input_result)
            get_tree().quit(1)
            return
        print("NATIVE_EDITOR_WEATHER_OK mode=",mode," changed=",count," moved=",moved," mass_error=",mass)
    # Cancel a job and verify its result cannot mutate the live terrain.
    if not _brush.start_weather(Vector2(128,112),4.0,2.0,0).is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: async cancel dispatch")
        get_tree().quit(1)
        return
    _brush.cancel_weather()
    var cancel_deadline := Time.get_ticks_msec()+10000
    while _brush.weather_busy() and Time.get_ticks_msec()<cancel_deadline:
        await get_tree().process_frame
    if _brush.weather_busy() or float(data.call("get_height",weather_center))!=peak:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: cancelled worker wrote live heights")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_ASYNC_CANCEL_OK")
    if _brush.undo()!="Native undo applied." or not is_zero_approx(float(data.call("get_height",weather_center))):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Weather setup undo")
        get_tree().quit(1)
        return
    # Native batch Smooth must visibly reduce a broad peak, not just average
    # four .25m neighbors. Compare same pre-edit hill and exact undo.
    var smooth_peak := float(data.call("get_height",center))
    _brush.begin()
    var smooth_error := _brush.dab(center,2,24.0,6.0)
    _brush.end()
    var smoothed := float(data.call("get_height",center))
    var filter_m := _brush.last_filter_half_width_m
    if not smooth_error.is_empty() or _brush.last_changed_cells<=0 or smooth_peak-smoothed<0.25 or filter_m<8.0 or _brush.undo()!="Native undo applied." or float(data.call("get_height",center))!=smooth_peak:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: scaled Smooth "+smooth_error+" peak "+str(smooth_peak)+" -> "+str(smoothed))
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_SMOOTH_OK before=",smooth_peak," after=",smoothed," filter_m=",filter_m," plan_us=",_brush.last_plan_us," write_us=",_brush.last_write_us)
    var target := Vector3(128,0,64)
    var original_target := float(data.call("get_height",target))
    _brush.begin()
    var lower_error := _brush.dab(target,1,8.0,1.0)
    _brush.end()
    if not lower_error.is_empty() or absf(float(data.call("get_height",target))-(original_target-1.0))>0.00001 or _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: native Lower")
        get_tree().quit(1)
        return
    _brush.begin()
    var flatten_error := _brush.dab(target,3,8.0,12.0)
    _brush.end()
    if not flatten_error.is_empty() or _brush.last_changed_cells<=0 or float(data.call("get_height",target))!=original_target or _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: native Flatten")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_NATIVE_BATCH_OK lower=true flatten=true undo=true")
    # Exercise the actual editor queue/pump/release lifecycle, including
    # the native scheduled bypass and one-dab-per-pump guarantee.
    var queue_a := Vector3(200,0,200)
    var queue_b := Vector3(208,0,200)
    var queue_before := float(data.call("get_height",queue_a))
    var queue_end_before := float(data.call("get_height",queue_b))
    _brush.begin()
    _corridor_tool=0
    _corridor_radius=4.0
    _corridor_power=1.0
    _stroke_active=true
    _begin_basic()
    _offer_basic(Vector2(queue_a.x,queue_a.z))
    _offer_basic(Vector2(queue_b.x,queue_b.z))
    if _stroke_sampler.pending_count()!=11 or float(data.call("get_height",queue_a))!=queue_before:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: queued input mutation or count")
        get_tree().quit(1)
        return
    _pump_basic()
    if _basic_dabs!=1 or _stroke_sampler.pending_count()!=10 or not _stroke_active:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: frame pump budget")
        get_tree().quit(1)
        return
    for frame in range(30):
        if _stroke_sampler.pending_count()==0:
            break
        await get_tree().process_frame
    _finish_stroke(true)
    if _stroke_active or _basic_dabs!=11 or float(data.call("get_height",queue_a))<=queue_before or float(data.call("get_height",queue_b))<=queue_end_before or _brush.undo()!="Native undo applied." or float(data.call("get_height",queue_a))!=queue_before or float(data.call("get_height",queue_b))!=queue_end_before:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: queued release / undo")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_STROKE_QUEUE_OK dabs=",_basic_dabs," max_dab_us=",_basic_max_us," undo=true")
    # Actual interactive policy, not offline deterministic replay. A burst
    # of 10 interpolated dabs and a 90-degree turn must select latest only.
    var follow_a:=Vector2(240,240)
    var follow_b:=Vector2(248,240)
    var follow_c:=Vector2(248,248)
    _brush.begin()
    _corridor_tool=0
    _corridor_radius=2.0
    _corridor_power=1.0
    _stroke_active=true
    _begin_basic(true)
    _offer_basic(follow_a)
    _pump_basic()
    _offer_basic(follow_b)
    _offer_basic(follow_c)
    if _stroke_sampler.pending_count()!=1:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: live newest target cap")
        get_tree().quit(1)
        return
    _pump_basic()
    _finish_stroke(true)
    if _basic_dabs!=2 or float(data.call("get_height",Vector3(248,0,248)))!=1.0 or float(data.call("get_height",Vector3(248,0,240)))!=0.0 or _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: live turn target/undo")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_FINGER_FOLLOW_OK pending_max=1 old_turn_untouched=true")
    # Large worker is in flight when input changes direction. Ensure the
    # completed old-direction plan is discarded before native writes.
    var async_a:=Vector2(300,300)
    var async_b:=Vector2(310,300)
    var async_c:=Vector2(310,310)
    _brush.begin()
    _corridor_tool=0
    _corridor_radius=16.0
    _corridor_power=1.0
    _stroke_active=true
    _begin_basic(true)
    _offer_basic(async_a)
    _offer_basic(async_b)
    _pump_basic()
    if not _brush.smooth_busy():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: live turn async dispatch")
        get_tree().quit(1)
        return
    _offer_basic(async_c)
    var follow_deadline:=Time.get_ticks_msec()+10000
    while (_brush.smooth_busy() or _stroke_sampler.pending_count()>0) and Time.get_ticks_msec()<follow_deadline:
        await get_tree().process_frame
    if _basic_live_discarded!=1 or _basic_dabs!=1 or _brush.smooth_busy() or _stroke_sampler.pending_count()!=0 or float(data.call("get_height",Vector3(310,0,310)))!=1.0:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: stale worker turn discard")
        get_tree().quit(1)
        return
    _finish_stroke(true)
    if _brush.undo()!="Native undo applied." or float(data.call("get_height",Vector3(310,0,310)))!=0.0:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: live async undo")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_FINGER_WORKER_OK discarded=1 committed=1")
    # Same tiny Smooth transaction on the existing worker and the direct
    # live path. Restore exact RF after every trial. Report timing only.
    for follow_mode in range(3):
        var follow_pos:=Vector2(64,64)
        var old_plan: Dictionary=data.call("tf_plan_brush",follow_pos,2,1.0,6.0,0.0,follow_mode)
        # Plant a local non-flat fixture so a successful test cannot be no-op.
        var fixture: Dictionary=data.call("tf_plan_brush",follow_pos,0,0.75,2.0,0.0)
        var seed: Dictionary=data.call("tf_write_brush",fixture["changes"])
        if not str(seed["error"]).is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: tiny smooth fixture")
            get_tree().quit(1)
            return
        old_plan=data.call("tf_plan_brush",follow_pos,2,1.0,6.0,0.0,follow_mode)
        if old_plan["changes"].is_empty() or not _small_smooth_sync(1.0,0.25,follow_mode) or _small_smooth_sync(24.0,0.25,follow_mode):
            push_error("NATIVE_EDITOR_BRUSH_FAIL: tiny smooth gate")
            get_tree().quit(1)
            return
        var worker_times: Array[int]=[]
        var direct_times: Array[int]=[]
        for repetition in range(3):
            for live in ([false,true] if repetition%2==0 else [true,false]):
                _brush.begin()
                _corridor_tool=2
                _corridor_radius=1.0
                _corridor_power=6.0
                _stroke_active=true
                _smooth_mode.select(follow_mode)
                _begin_basic(live)
                _offer_basic(follow_pos)
                var follow_start:=Time.get_ticks_usec()
                _pump_first_small_tap()
                if not live:
                    _pump_basic()
                    var deadline:=Time.get_ticks_msec()+10000
                    while _brush.smooth_busy() and Time.get_ticks_msec()<deadline:
                        await get_tree().process_frame
                var elapsed:=Time.get_ticks_usec()-follow_start
                if _basic_dabs!=1 or _brush.smooth_busy() or _brush.after!=old_plan["changes"]:
                    push_error("NATIVE_EDITOR_BRUSH_FAIL: tiny smooth exact parity")
                    get_tree().quit(1)
                    return
                if live:
                    direct_times.append(elapsed)
                else:
                    worker_times.append(elapsed)
                _finish_stroke(true)
                if _brush.undo()!="Native undo applied.":
                    push_error("NATIVE_EDITOR_BRUSH_FAIL: tiny smooth undo")
                    get_tree().quit(1)
                    return
        var restored: Dictionary=data.call("tf_write_brush",fixture["originals"])
        if not str(restored["error"]).is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: tiny smooth fixture restore")
            get_tree().quit(1)
            return
        worker_times.sort()
        direct_times.sort()
        print("NATIVE_EDITOR_TINY_SMOOTH_OK mode=",follow_mode," worker_wall_us=",worker_times[1]," direct_wall_us=",direct_times[1]," exact=true")
    _smooth_mode.select(0)
    # Straight fast motion uses one sweep, no obsolete dab replay. Test
    # previous center unchanged, midpoint filled, newest endpoint exact.
    _brush.begin()
    _corridor_tool=0
    _corridor_radius=1.0
    _corridor_power=1.0
    _stroke_active=true
    _begin_basic(true)
    _offer_basic(Vector2(280,280))
    _pump_basic()
    _offer_basic(Vector2(281,280))
    _offer_basic(Vector2(282,280))
    _offer_basic(Vector2(283,280))
    _pump_basic()
    _finish_stroke(true)
    if _basic_live_sweeps!=1 or _basic_dabs!=2 or float(data.call("get_height",Vector3(280,0,280)))!=1.0 or float(data.call("get_height",Vector3(282,0,280)))!=1.0 or float(data.call("get_height",Vector3(283,0,280)))!=1.0 or _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: fast straight sweep")
        get_tree().quit(1)
        return
    var follow_sampler = preload("res://addons/terraforge_native/native_stroke_sampler.gd").new()
    follow_sampler.begin(0.25,true)
    follow_sampler.offer(Vector2(0,0))
    follow_sampler.take_next()
    follow_sampler.offer(Vector2(2,0))
    follow_sampler.offer(Vector2(2,2))
    if follow_sampler.live_sweep_start(1.0).is_finite():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: sweep corner shortcut")
        get_tree().quit(1)
        return
    follow_sampler.take_next()
    follow_sampler.break_path()
    follow_sampler.offer(Vector2(2.1,2))
    if not follow_sampler.live_should_discard() or follow_sampler.live_sweep_start(1.0).is_finite():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: sweep ray break")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_FINGER_SWEEP_OK straight_gap_filled=true corner_bridge=false ray_break=true")
    for release_tool in [0,1,3]:
        _brush.begin()
        _corridor_tool=release_tool
        _corridor_radius=4.0
        _corridor_power=1.0
        _stroke_active=true
        _begin_basic()
        _offer_basic(Vector2(queue_a.x,queue_a.z))
        _offer_basic(Vector2(queue_b.x,queue_b.z))
        _pump_basic()
        if _basic_dabs!=1 or _stroke_sampler.pending_count()!=10:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: release backlog setup")
            get_tree().quit(1)
            return
        var release_height := float(data.call("get_height",queue_a))
        var release_end := float(data.call("get_height",queue_b))
        var release_map := _brush.after.duplicate()
        var release_event := InputEventScreenTouch.new()
        release_event.index=7
        release_event.pressed=false
        _touch_index=7
        _touch_session=true
        _input(release_event)
        for frame in range(12):
            await get_tree().process_frame
        if _stroke_active or _stroke_sampler.pending_count()!=0 or _basic_dabs!=1 or float(data.call("get_height",queue_a))!=release_height or float(data.call("get_height",queue_b))!=release_end:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: late write after release")
            get_tree().quit(1)
            return
        if not release_map.is_empty():
            if _brush.history.back()["after"]!=release_map or _brush.undo()!="Native undo applied.":
                push_error("NATIVE_EDITOR_BRUSH_FAIL: release prefix history")
                get_tree().quit(1)
                return
        print("NATIVE_EDITOR_RELEASE_STOP_OK tool=",release_tool," pending=0 late_writes=0")
    # R4a: exact union-capacity decisions versus the old complete scan.
    # Synthetic dictionaries exercise both common O(1) and overflow paths.
    var hist_a: Dictionary={}
    var hist_b: Dictionary={}
    var hist_c: Dictionary={}
    for idx in range(65000):
        hist_a[Vector2i(idx,0)]=1.0
        hist_b[Vector2i(idx+32500,0)]=2.0
        hist_c[Vector2i(idx,1)]=3.0
    var hist_cases := [[{},hist_a,131072],[hist_a,hist_b,131072],[hist_a,hist_b,97500],[hist_a,hist_b,97499],[hist_a,hist_c,129999],[hist_a,hist_c,130000],[hist_a,{},64999]]
    for hist_case in range(hist_cases.size()):
        var hist_prior: Dictionary=hist_cases[hist_case][0]
        var hist_in: Dictionary=hist_cases[hist_case][1]
        var hist_limit: int=hist_cases[hist_case][2]
        var old_hist_times: Array[int]=[]
        var new_hist_times: Array[int]=[]
        var old_split := false
        var new_split := false
        for repetition in range(5):
            for fast_path in ([false,true] if repetition%2==0 else [true,false]):
                var history_start := Time.get_ticks_usec()
                if fast_path:
                    new_split=_brush.history_needs_split(hist_prior,hist_in,hist_limit)
                    new_hist_times.append(Time.get_ticks_usec()-history_start)
                else:
                    var overlap := 0
                    for key in hist_in:
                        if hist_prior.has(key):
                            overlap+=1
                    old_split=hist_prior.size()+hist_in.size()-overlap>hist_limit
                    old_hist_times.append(Time.get_ticks_usec()-history_start)
            if old_split!=new_split:
                push_error("NATIVE_EDITOR_BRUSH_FAIL: history split parity "+str(hist_case))
                get_tree().quit(1)
                return
        old_hist_times.sort()
        new_hist_times.sort()
        print("NATIVE_EDITOR_HISTORY_FAST_OK case=",hist_case," legacy_us=",old_hist_times[2]," fast_us=",new_hist_times[2]," split=",new_split)
    # Undo/reapply now relies on native all-before-write validation. Reject
    # an invalid second key without changing the first valid key.
    var atomic_key := Vector2i(800,800)
    var atomic_height := float(data.call("get_height",Vector3(200,0,200)))
    if _brush._apply({atomic_key:atomic_height+1.0,Vector2i(-999999,-999999):0.0}) or float(data.call("get_height",Vector3(200,0,200)))!=atomic_height:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: native history atomic rejection")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_HISTORY_ATOMIC_OK")
    # R3a: stationary camera: native height change must not force all LOD
    # transforms to recenter. Probe the same mesher snap used by physics tick.
    var snap_plan: Dictionary=data.call("tf_plan_brush",Vector2(192,192),0,4.0,1.0,0.0)
    if not str(snap_plan["error"]).is_empty() or snap_plan["changes"].is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: mesh snap fixture")
        get_tree().quit(1)
        return
    var old_snap_times: Array[int]=[]
    var new_snap_times: Array[int]=[]
    var snap_totals := [0,0]
    for repetition in range(5):
        for preserve in ([false,true] if repetition%2==0 else [true,false]):
            _active.call("snap")
            var count_before := int(_active.call("tf_mesh_recenter_count",true))
            var edited: Dictionary=data.call("tf_write_brush",snap_plan["changes"],true,true,preserve)
            var snap_start := Time.get_ticks_usec()
            var count_after := int(_active.call("tf_mesh_recenter_count",true))
            var snap_elapsed := Time.get_ticks_usec()-snap_start
            var restored: Dictionary=data.call("tf_write_brush",snap_plan["originals"],true,true,false)
            if count_before<0 or not str(edited["error"]).is_empty() or not str(restored["error"]).is_empty() or edited["actual"]!=snap_plan["changes"] or restored["actual"]!=snap_plan["originals"] or bool(edited["profile"]["mesh_target_preserved"])!=preserve or count_after-count_before!=(0 if preserve else 1):
                push_error("NATIVE_EDITOR_BRUSH_FAIL: mesh snap parity")
                get_tree().quit(1)
                return
            snap_totals[int(preserve)]+=count_after-count_before
            if preserve:
                new_snap_times.append(snap_elapsed)
            else:
                old_snap_times.append(snap_elapsed)
    old_snap_times.sort()
    new_snap_times.sort()
    print("NATIVE_EDITOR_MESH_SNAP_OK legacy_recenters=",snap_totals[0]," preserved_recenters=",snap_totals[1]," legacy_us=",old_snap_times[2]," preserved_us=",new_snap_times[2])
    # Small interior vs region seam: actual native transaction counters.
    var region_size := int(_active.call("get_region_size"))
    var spacing := float(_active.get("vertex_spacing"))
    var layer_bytes := region_size*region_size*4
    var centers := [Vector3(192,0,192),Vector3(256,0,192)]
    for i in range(centers.size()):
        var p: Vector3 = centers[i]
        var previous := float(data.call("get_height",p))
        _brush.begin()
        var profile_error := _brush.dab(p,0,2.0,1.0)
        _brush.end()
        var profile := _brush.last_write_profile
        var expected := i+1
        if not profile_error.is_empty() or not bool(profile.get("incremental_expected",false)) or int(profile.get("dirty_regions",0))!=expected or int(profile.get("layer_bytes_est",0))!=expected*layer_bytes or int(profile.get("changed_samples",0))<=0:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: upload profile "+str(profile)+" "+profile_error)
            get_tree().quit(1)
            return
        print("NATIVE_EDITOR_UPLOAD_PROFILE_OK case=",i," spacing=",spacing," profile=",JSON.stringify(profile))
        if _brush.undo()!="Native undo applied." or float(data.call("get_height",p))!=previous:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: upload profile undo")
            get_tree().quit(1)
            return
    # R2a: exact native transaction with 1, 2 and 4 edited layers.
    # Real signal callback counts; texture payload remains the same.
    var publish_cases := [Vector2(192,192),Vector2(256,192),Vector2(256,256)]
    for publish_case in range(publish_cases.size()):
        var publish_plan: Dictionary=data.call("tf_plan_brush",publish_cases[publish_case],0,4.0,1.0,0.0)
        if not str(publish_plan["error"]).is_empty() or publish_plan["changes"].is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: publish plan")
            get_tree().quit(1)
            return
        var legacy_publish: Array[int]=[]
        var grouped_publish: Array[int]=[]
        var signal_counts := [0,0]
        var signal_box := [0]
        var on_height := func(): signal_box[0]+=1
        data.connect("height_maps_changed",on_height)
        var publish_valid := true
        var expected_layers: int = [1,2,4][publish_case]
        for repetition in range(5):
            for grouped in ([false,true] if repetition%2==0 else [true,false]):
                signal_box[0]=0
                var published: Dictionary=data.call("tf_write_brush",publish_plan["changes"],true,grouped)
                var observed := int(signal_box[0])
                var profile: Dictionary=published.get("profile",{})
                var restored: Dictionary=data.call("tf_write_brush",publish_plan["originals"],true,grouped)
                if not str(published["error"]).is_empty() or not str(restored["error"]).is_empty() or published["actual"]!=publish_plan["changes"] or restored["actual"]!=publish_plan["originals"] or int(profile.get("uploaded_layers",0))!=expected_layers or int(profile.get("layer_bytes_est",0))!=expected_layers*layer_bytes or observed!=(1 if grouped else expected_layers):
                    publish_valid=false
                    break
                signal_counts[int(grouped)]=observed
                if grouped:
                    grouped_publish.append(int(profile["publish_cpu_us"]))
                else:
                    legacy_publish.append(int(profile["publish_cpu_us"]))
            if not publish_valid:
                break
        data.disconnect("height_maps_changed",on_height)
        if not publish_valid:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: publish coalesce parity "+str(publish_case))
            get_tree().quit(1)
            return
        legacy_publish.sort()
        grouped_publish.sort()
        print("NATIVE_EDITOR_PUBLISH_COALESCE_OK layers=",expected_layers," legacy_signals=",signal_counts[0]," grouped_signals=",signal_counts[1]," legacy_us=",legacy_publish[2]," grouped_us=",grouped_publish[2]," bytes=",expected_layers*layer_bytes)
    # R5a: exact plan parity, same-run timings, including missing neighbor and hole.
    var basic_cases := [[Vector2(192,192),2.0],[Vector2(256,256),24.0],[Vector2(384,384),36.0],[Vector2(0,0),24.0]]
    var basic_hole_pos := Vector3(256,0,256)
    var basic_control := int(data.call("get_control",basic_hole_pos))
    data.call("set_control_hole",basic_hole_pos,true)
    for basic_case in range(basic_cases.size()):
        var basic_center: Vector2=basic_cases[basic_case][0]
        var basic_radius: float=basic_cases[basic_case][1]
        for basic_tool in [0,1,3]:
            var scalar_plan_times: Array[int]=[]
            var bulk_plan_times: Array[int]=[]
            var plan_samples := 0
            for repetition in range(5):
                var scalar_basic: Dictionary={}
                var bulk_basic: Dictionary={}
                for fast_plan in ([false,true] if repetition%2==0 else [true,false]):
                    var basic_started := Time.get_ticks_usec()
                    var basic_result: Dictionary=data.call("tf_plan_brush",basic_center,basic_tool,basic_radius,1.0,1.25,0,fast_plan)
                    var basic_elapsed := Time.get_ticks_usec()-basic_started
                    if fast_plan:
                        bulk_basic=basic_result
                        bulk_plan_times.append(basic_elapsed)
                    else:
                        scalar_basic=basic_result
                        scalar_plan_times.append(basic_elapsed)
                if not str(scalar_basic["error"]).is_empty() or not str(bulk_basic["error"]).is_empty() or scalar_basic["changes"]!=bulk_basic["changes"] or scalar_basic["originals"]!=bulk_basic["originals"] or bool(bulk_basic["bulk_basic_used"])!=(basic_case!=0):
                    data.call("set_control",basic_hole_pos,basic_control)
                    push_error("NATIVE_EDITOR_BRUSH_FAIL: bulk basic parity")
                    get_tree().quit(1)
                    return
                plan_samples=bulk_basic["changes"].size()
            scalar_plan_times.sort()
            bulk_plan_times.sort()
            print("NATIVE_EDITOR_BASIC_BULK_OK case=",basic_case," tool=",basic_tool," samples=",plan_samples," scalar_us=",scalar_plan_times[2]," bulk_us=",bulk_plan_times[2])
    data.call("set_control",basic_hole_pos,basic_control)
    # Q6d2: same native write dictionaries, scalar vs cached validation.
    # Compare exact readback/restore, reject invalid transaction without
    # touching a valid sample. Alternate order on the same runner.
    var write_centers := [Vector2(192,192),Vector2(256,256),Vector2(384,384)]
    var write_radii := [2.0,24.0,36.0]
    for write_case in range(3):
        var write_plan: Dictionary=data.call("tf_plan_brush",write_centers[write_case],0,write_radii[write_case],1.0,0.0)
        if not str(write_plan["error"]).is_empty() or write_plan["changes"].is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: cached write fixture")
            get_tree().quit(1)
            return
        var old_times: Array[int]=[]
        var new_times: Array[int]=[]
        var old_total: Array[int]=[]
        var new_total: Array[int]=[]
        var resolved := 0
        for repetition in range(3):
            for use_cache in ([false,true] if repetition%2==0 else [true,false]):
                var write_started := Time.get_ticks_usec()
                var write_out: Dictionary=data.call("tf_write_brush",write_plan["changes"],use_cache)
                var total_us := Time.get_ticks_usec()-write_started
                var restore_out: Dictionary=data.call("tf_write_brush",write_plan["originals"],use_cache)
                if not str(write_out["error"]).is_empty() or not str(restore_out["error"]).is_empty() or write_out["actual"]!=write_plan["changes"] or restore_out["actual"]!=write_plan["originals"]:
                    push_error("NATIVE_EDITOR_BRUSH_FAIL: cached write parity "+str(write_case))
                    get_tree().quit(1)
                    return
                var validate_us := int(write_out["profile"]["validate_us"])
                if use_cache:
                    new_times.append(validate_us)
                    new_total.append(total_us)
                    resolved=int(write_out["profile"]["resolved_regions"])
                    if resolved!=int(write_out["profile"]["dirty_regions"]):
                        push_error("NATIVE_EDITOR_BRUSH_FAIL: cached write region count")
                        get_tree().quit(1)
                        return
                else:
                    old_times.append(validate_us)
                    old_total.append(total_us)
        old_times.sort()
        new_times.sort()
        old_total.sort()
        new_total.sort()
        print("NATIVE_EDITOR_WRITE_CACHE_OK case=",write_case," samples=",write_plan["changes"].size()," regions=",resolved," scalar_validate_us=",old_times[1]," cached_validate_us=",new_times[1]," scalar_total_us=",old_total[1]," cached_total_us=",new_total[1])
    var valid_key := Vector2i(768,768)
    var valid_pos := Vector3(192,0,192)
    var valid_height := float(data.call("get_height",valid_pos))
    for use_cache in [false,true]:
        var rejected: Dictionary=data.call("tf_write_brush",{valid_key:valid_height+1.0,Vector2i(-999999,-999999):1.0},use_cache)
        if str(rejected["error"]).is_empty() or float(data.call("get_height",valid_pos))!=valid_height:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: invalid cached transaction")
            get_tree().quit(1)
            return
    var blocked_pos := Vector3(192.25,0,192)
    var blocked_key := valid_key+Vector2i.RIGHT
    var control_before := int(data.call("get_control",blocked_pos))
    data.call("set_control_hole",blocked_pos,true)
    var blocked_out: Dictionary=data.call("tf_write_brush",{valid_key:valid_height+1.0,blocked_key:1.0},true)
    data.call("set_control",blocked_pos,control_before)
    if str(blocked_out["error"]).is_empty() or float(data.call("get_height",valid_pos))!=valid_height:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: cached transaction hole")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_WRITE_CACHE_REJECT_OK atomic=true hole=true")
    # R5c1: disposable exact plans may reuse the result dictionary without
    # constructing another hash table. Verify legacy/opt-in result parity.
    var reuse_centers := [Vector2(192,192),Vector2(256,256),Vector2(384,384)]
    var reuse_radii := [2.0,24.0,36.0]
    for reuse_case in range(3):
        var reuse_plan: Dictionary=data.call("tf_plan_brush",reuse_centers[reuse_case],0,reuse_radii[reuse_case],1.0,0.0)
        if not str(reuse_plan["error"]).is_empty() or reuse_plan["changes"].is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: reuse plan")
            get_tree().quit(1)
            return
        var reuse_old: Array[int]=[]
        var reuse_new: Array[int]=[]
        var reuse_old_write: Array[int]=[]
        var reuse_new_write: Array[int]=[]
        for repetition in range(5):
            for reuse in ([false,true] if repetition%2==0 else [true,false]):
                var reuse_started := Time.get_ticks_usec()
                var reuse_out: Dictionary=data.call("tf_write_brush",reuse_plan["changes"],true,true,true,reuse)
                var reuse_elapsed := Time.get_ticks_usec()-reuse_started
                var reuse_restore: Dictionary=data.call("tf_write_brush",reuse_plan["originals"],true,true,true,false)
                if not str(reuse_out["error"]).is_empty() or not str(reuse_restore["error"]).is_empty() or reuse_out["actual"]!=reuse_plan["changes"] or reuse_restore["actual"]!=reuse_plan["originals"] or bool(reuse_out["profile"]["exact_result_reused"])!=reuse:
                    push_error("NATIVE_EDITOR_BRUSH_FAIL: reuse result parity")
                    get_tree().quit(1)
                    return
                if reuse:
                    reuse_new.append(reuse_elapsed)
                    reuse_new_write.append(int(reuse_out["profile"]["pixel_write_us"]))
                else:
                    reuse_old.append(reuse_elapsed)
                    reuse_old_write.append(int(reuse_out["profile"]["pixel_write_us"]))
        reuse_old.sort()
        reuse_new.sort()
        reuse_old_write.sort()
        reuse_new_write.sort()
        print("NATIVE_EDITOR_EXACT_REUSE_OK case=",reuse_case," legacy_us=",reuse_old[2]," reuse_us=",reuse_new[2]," legacy_write_us=",reuse_old_write[2]," reuse_write_us=",reuse_new_write[2])
    # A no-op, rounded double or integer must not alias the input.
    var reuse_key := Vector2i(768,768)
    var reuse_neighbor := reuse_key+Vector2i.RIGHT
    var reuse_old_h := float(data.call("get_height",Vector3(192,0,192)))
    var reuse_old_n := float(data.call("get_height",Vector3(192.25,0,192)))
    var mixed: Dictionary={reuse_key:reuse_old_h,reuse_neighbor:0.123456789123}
    var mixed_out: Dictionary=data.call("tf_write_brush",mixed,true,true,true,true)
    if not str(mixed_out["error"]).is_empty() or bool(mixed_out["profile"]["exact_result_reused"]) or mixed_out["actual"].has(reuse_key) or not mixed_out["actual"].has(reuse_neighbor):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: reuse fallback")
        get_tree().quit(1)
        return
    var mixed_restore: Dictionary=data.call("tf_write_brush",{reuse_neighbor:reuse_old_n})
    if not str(mixed_restore["error"]).is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: reuse fallback restore")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_EXACT_REUSE_FALLBACK_OK")
    # R5c3a: isolate raw validation; same writes/readback and exact result reuse.
    var rv_centers := [Vector2(192,192),Vector2(256,256),Vector2(384,384)]
    var rv_radii := [2.0,24.0,36.0]
    for rv_case in range(3):
        var rv_plan: Dictionary=data.call("tf_plan_brush",rv_centers[rv_case],0,rv_radii[rv_case],1.0,0.0)
        if not str(rv_plan["error"]).is_empty() or rv_plan["changes"].is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: raw validation plan")
            get_tree().quit(1)
            return
        var rv_old: Array[int]=[]
        var rv_new: Array[int]=[]
        var rv_old_total: Array[int]=[]
        var rv_new_total: Array[int]=[]
        var rv_regions := 0
        for repetition in range(5):
            for fast in ([false,true] if repetition%2==0 else [true,false]):
                var rv_start := Time.get_ticks_usec()
                var rv_out: Dictionary=data.call("tf_write_brush",rv_plan["changes"],true,true,true,true,fast)
                var rv_total := Time.get_ticks_usec()-rv_start
                var rv_restore: Dictionary=data.call("tf_write_brush",rv_plan["originals"],true,true,true,false,fast)
                if not str(rv_out["error"]).is_empty() or not str(rv_restore["error"]).is_empty() or rv_out["actual"]!=rv_plan["changes"] or rv_restore["actual"]!=rv_plan["originals"]:
                    push_error("NATIVE_EDITOR_BRUSH_FAIL: raw validation parity")
                    get_tree().quit(1)
                    return
                var rv_profile: Dictionary=rv_out["profile"]
                if fast:
                    rv_regions=int(rv_profile["raw_validate_regions"])
                    if int(rv_profile["raw_validate_bytes_est"])>8*1024*1024 or (rv_case==0 and rv_regions!=0) or (rv_case>0 and rv_regions<=0):
                        push_error("NATIVE_EDITOR_BRUSH_FAIL: raw validation budget")
                        get_tree().quit(1)
                        return
                    rv_new.append(int(rv_profile["validate_us"]))
                    rv_new_total.append(rv_total)
                else:
                    rv_old.append(int(rv_profile["validate_us"]))
                    rv_old_total.append(rv_total)
        rv_old.sort()
        rv_new.sort()
        rv_old_total.sort()
        rv_new_total.sort()
        print("NATIVE_EDITOR_RAW_VALIDATE_OK case=",rv_case," regions=",rv_regions," legacy_us=",rv_old[2]," raw_us=",rv_new[2]," legacy_total_us=",rv_old_total[2]," raw_total_us=",rv_new_total[2])
    # Force raw path with a large dictionary containing a hole, then invalid key.
    var rv_reject_plan: Dictionary=data.call("tf_plan_brush",Vector2(256,256),0,24.0,1.0,0.0)
    if rv_reject_plan["changes"].size()<4096:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: raw rejection fixture")
        get_tree().quit(1)
        return
    var rv_bad: Dictionary=rv_reject_plan["changes"].duplicate()
    var rv_hole := Vector3(256,0,256)
    var rv_control := int(data.call("get_control",rv_hole))
    var rv_hole_key := Vector2i(1024,1024)
    var rv_valid_key: Vector2i=rv_bad.keys()[0]
    var rv_valid_pos := Vector3(rv_valid_key.x*spacing,0,rv_valid_key.y*spacing)
    var rv_valid_old := float(data.call("get_height",rv_valid_pos))
    data.call("set_control_hole",rv_hole,true)
    rv_bad[rv_hole_key]=1.0
    var rv_hole_out: Dictionary=data.call("tf_write_brush",rv_bad,true,true,true,true,true)
    data.call("set_control",rv_hole,rv_control)
    rv_bad=rv_reject_plan["changes"].duplicate()
    rv_bad[Vector2i(-999999,-999999)]=1.0
    var rv_invalid_out: Dictionary=data.call("tf_write_brush",rv_bad,true,true,true,true,true)
    if str(rv_hole_out["error"]).is_empty() or str(rv_invalid_out["error"]).is_empty() or float(data.call("get_height",rv_valid_pos))!=rv_valid_old:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: raw validation atomic reject")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_RAW_VALIDATE_REJECT_OK")
    # Compare three native modes on identical Gaussian hill and micro-ripple.
    # Restore the isolated 273x273 fixture before the storage/reopen gate.
    var multi_center := Vector2(320,320)
    var multi_key := Vector2i(1280,1280)
    var multi_originals := {}
    var multi_hill := {}
    var multi_ripple := {}
    for z in range(-136,137):
        for x in range(-136,137):
            var key := multi_key+Vector2i(x,z)
            var pos := Vector3(key.x*0.25,0,key.y*0.25)
            multi_originals[key]=float(data.call("get_height",pos))
            var h := 13.25*exp(-float(x*x+z*z)*0.0625/128.0)
            multi_hill[key]=h
            multi_ripple[key]=h+0.2*cos(TAU*x/8.0)*cos(TAU*z/8.0)
    var peak_plain: Array[float] = []
    var peak_detail: Array[float] = []
    var mode_times: Array[int] = []
    for variant in [multi_hill,multi_ripple]:
        var setup: Dictionary = data.call("tf_write_brush",variant)
        if not str(setup["error"]).is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: multiscale setup")
            get_tree().quit(1)
            return
        for mode in range(3):
            var start_us := Time.get_ticks_usec()
            var plan: Dictionary = data.call("tf_plan_brush",multi_center,2,24.0,6.0,0.0,mode)
            var elapsed := Time.get_ticks_usec()-start_us
            if not str(plan["error"]).is_empty() or not plan["changes"].has(multi_key):
                push_error("NATIVE_EDITOR_BRUSH_FAIL: multiscale plan "+str(mode)+" "+str(plan["error"]))
                get_tree().quit(1)
                return
            if variant==multi_hill:
                peak_plain.append(float(plan["changes"][multi_key]))
                mode_times.append(elapsed)
            else:
                peak_detail.append(float(plan["changes"][multi_key]))
    var restore: Dictionary = data.call("tf_write_brush",multi_originals)
    if not str(restore["error"]).is_empty():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: multiscale restore")
        get_tree().quit(1)
        return
    var retention: Array[float] = []
    for mode in range(3):
        retention.append(absf(peak_detail[mode]-peak_plain[mode])/0.2)
    if retention[0]>0.15 or retention[1]<0.8 or retention[2]>0.15 or 13.25-peak_plain[1]<1.0 or absf(13.25-peak_plain[2])>0.25:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: multiscale metrics "+str(retention)+" "+str(peak_plain))
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_MULTISCALE_OK peaks=",peak_plain," retention=",retention," plan_us=",mode_times)
    # Actual panel selection -> captured gesture mode -> scheduler -> native write.
    _tool_select.select(2)
    _on_tool_changed(2)
    if not _advanced_row.visible or not _smooth_mode.visible or _weather_mode.visible or _smooth_mode.get_item_count()!=3:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Smooth panel")
        get_tree().quit(1)
        return
    for mode in [0,1,2]:
        _smooth_mode.select(mode)
        _refresh_tool_help()
        if _tool_help.text.is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: Smooth help")
            get_tree().quit(1)
            return
        var expected_plan: Dictionary = data.call("tf_plan_brush",Vector2(center.x,center.z),2,24.0,6.0,0.0,mode)
        var center_key := Vector2i(roundi(center.x/spacing),roundi(center.z/spacing))
        if not str(expected_plan["error"]).is_empty() or not expected_plan["changes"].has(center_key):
            push_error("NATIVE_EDITOR_BRUSH_FAIL: Smooth UI reference plan")
            get_tree().quit(1)
            return
        _brush.begin()
        _corridor_tool=2
        _corridor_radius=24.0
        _corridor_power=6.0
        _stroke_active=true
        _begin_basic()
        _smooth_mode.select((mode+1)%3)
        _offer_basic(Vector2(center.x,center.z))
        _pump_basic()
        if not _brush.smooth_busy() or float(data.call("get_height",center))!=smooth_peak:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: Smooth queue dispatch changed terrain")
            get_tree().quit(1)
            return
        var live_smooth_deadline := Time.get_ticks_msec()+10000
        while _brush.smooth_busy() and Time.get_ticks_msec()<live_smooth_deadline:
            await get_tree().process_frame
        _finish_stroke(true)
        print("NATIVE_EDITOR_SMOOTH_QUEUE_TIMING mode=",mode," capture_us=",_brush.last_smooth_capture_us," worker_us=",_brush.last_smooth_worker_us," verify_us=",_brush.last_smooth_verify_us," commit_us=",_brush.last_smooth_commit_us," max_pump_us=",_basic_max_us)
        if _stroke_active or _basic_dabs!=1 or float(data.call("get_height",center))!=float(expected_plan["changes"][center_key]) or _brush.undo()!="Native undo applied." or float(data.call("get_height",center))!=smooth_peak:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: Smooth UI mode "+str(mode))
            get_tree().quit(1)
            return
    _smooth_mode.select(0)
    _tool_select.select(8)
    _on_tool_changed(8)
    if _smooth_mode.visible or not _weather_mode.visible:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: Smooth shared row")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_SMOOTH_UI_OK modes=3 frozen=true undo=true")
    # Q6d1: compare scalar/bulk on identical live RF, including region seams,
    # missing negative-coordinate neighbor, and a temporary control-map hole.
    for bulk_pos in [Vector2(center.x,center.z),Vector2(128,128),Vector2(0,0)]:
        for bulk_mode in [0,1,2]:
            var scalar_times: Array[int]=[]
            var bulk_times: Array[int]=[]
            var scalar_verify_times: Array[int]=[]
            var bulk_verify_times: Array[int]=[]
            for repeat in range(3):
                # Alternate order to reduce warm-cache bias.
                for use_bulk in ([false,true] if repeat%2==0 else [true,false]):
                    var sample_start := Time.get_ticks_usec()
                    var sample: Dictionary=data.call("tf_capture_smooth",bulk_pos,24.0,6.0,bulk_mode,use_bulk)
                    var elapsed := Time.get_ticks_usec()-sample_start
                    if not str(sample["error"]).is_empty():
                        push_error("NATIVE_EDITOR_BRUSH_FAIL: bulk capture")
                        get_tree().quit(1)
                        return
                    var verification_start := Time.get_ticks_usec()
                    var verified := bool(data.call("tf_verify_smooth_snapshot",sample,use_bulk))
                    var verify_elapsed := Time.get_ticks_usec()-verification_start
                    if not verified or not bool(data.call("tf_verify_smooth_snapshot",sample,not use_bulk)):
                        push_error("NATIVE_EDITOR_BRUSH_FAIL: bulk/scalar mismatch "+str(bulk_pos))
                        get_tree().quit(1)
                        return
                    if use_bulk:
                        bulk_times.append(elapsed)
                        bulk_verify_times.append(verify_elapsed)
                    else:
                        scalar_times.append(elapsed)
                        scalar_verify_times.append(verify_elapsed)
            scalar_times.sort()
            bulk_times.sort()
            scalar_verify_times.sort()
            bulk_verify_times.sort()
            print("NATIVE_EDITOR_BULK_RF_OK pos=",bulk_pos," mode=",bulk_mode," scalar_capture_us=",scalar_times[1]," bulk_capture_us=",bulk_times[1]," scalar_verify_us=",scalar_verify_times[1]," bulk_verify_us=",bulk_verify_times[1])
    var test_hole_pos := Vector3(128,0,128)
    var original_control := int(data.call("get_control",test_hole_pos))
    var hole_before: Dictionary=data.call("tf_capture_smooth",Vector2(128,128),4.0,6.0,1)
    data.call("set_control_hole",test_hole_pos,true)
    var hole_after: Dictionary=data.call("tf_capture_smooth",Vector2(128,128),4.0,6.0,1)
    var hole_ok := bool(data.call("get_control_hole",test_hole_pos)) and not bool(data.call("tf_verify_smooth_snapshot",hole_before,true)) and bool(data.call("tf_verify_smooth_snapshot",hole_after,false))
    data.call("set_control",test_hole_pos,original_control)
    if not hole_ok or not bool(data.call("tf_verify_smooth_snapshot",hole_before,true)):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: bulk hole parity")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_BULK_RF_HOLE_OK")
    # Q6c1: same native result on isolated worker, with full halo verification.
    var SmoothWorker = preload("res://addons/terraforge_native/native_smooth_worker.gd")
    var smooth_worker = SmoothWorker.new()
    for mode in [0,1,2]:
        var capture_start := Time.get_ticks_usec()
        var snap: Dictionary = data.call("tf_capture_smooth",Vector2(center.x,center.z),24.0,6.0,mode)
        var capture_us := Time.get_ticks_usec()-capture_start
        var reference: Dictionary = data.call("tf_plan_brush",Vector2(center.x,center.z),2,24.0,6.0,0.0,mode)
        if not str(snap["error"]).is_empty() or smooth_worker.start(snap)!=OK:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: smooth snapshot dispatch")
            smooth_worker.shutdown()
            get_tree().quit(1)
            return
        var outcome: Dictionary = {}
        var smooth_deadline := Time.get_ticks_msec()+10000
        while outcome.is_empty() and Time.get_ticks_msec()<smooth_deadline:
            await get_tree().process_frame
            outcome=smooth_worker.poll()
        var verify_start := Time.get_ticks_usec()
        var valid := bool(data.call("tf_verify_smooth_snapshot",snap))
        var verify_us := Time.get_ticks_usec()-verify_start
        if outcome.is_empty() or not str(outcome.get("error","invalid")).is_empty() or not valid or outcome["changes"]!=reference["changes"] or outcome["originals"]!=reference["originals"]:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: smooth worker parity "+str(mode))
            smooth_worker.shutdown()
            get_tree().quit(1)
            return
        print("NATIVE_EDITOR_ASYNC_SMOOTH_PARITY_OK mode=",mode," cells=",outcome["changes"].size()," capture_us=",capture_us," worker_us=",outcome["worker_us"]," verify_us=",verify_us)
    # R5c2a: real worker thread for basic plans, not yet wired to live input.
    for basic_worker_tool in [0,1,3]:
        for basic_worker_radius in [24.0,36.0]:
            var bw_center := Vector2(256,256)
            var bw_capture_start := Time.get_ticks_usec()
            var bw_snapshot: Dictionary=data.call("tf_capture_basic",bw_center,basic_worker_tool,basic_worker_radius,1.0,1.25)
            var bw_capture_us := Time.get_ticks_usec()-bw_capture_start
            var bw_ref_start := Time.get_ticks_usec()
            var bw_reference: Dictionary=data.call("tf_plan_brush",bw_center,basic_worker_tool,basic_worker_radius,1.0,1.25)
            var bw_ref_us := Time.get_ticks_usec()-bw_ref_start
            if not str(bw_snapshot["error"]).is_empty() or smooth_worker.start(bw_snapshot)!=OK:
                push_error("NATIVE_EDITOR_BRUSH_FAIL: basic worker dispatch")
                smooth_worker.shutdown()
                get_tree().quit(1)
                return
            var bw_outcome: Dictionary={}
            var bw_deadline := Time.get_ticks_msec()+10000
            while bw_outcome.is_empty() and Time.get_ticks_msec()<bw_deadline:
                await get_tree().process_frame
                bw_outcome=smooth_worker.poll()
            var bw_verify_start := Time.get_ticks_usec()
            var bw_valid := bool(data.call("tf_verify_basic_snapshot",bw_snapshot))
            var bw_verify_us := Time.get_ticks_usec()-bw_verify_start
            if bw_outcome.is_empty() or not str(bw_outcome.get("error","invalid")).is_empty() or not bw_valid or bw_outcome["changes"]!=bw_reference["changes"] or bw_outcome["originals"]!=bw_reference["originals"]:
                push_error("NATIVE_EDITOR_BRUSH_FAIL: basic worker parity")
                smooth_worker.shutdown()
                get_tree().quit(1)
                return
            print("NATIVE_EDITOR_BASIC_WORKER_OK tool=",basic_worker_tool," radius=",basic_worker_radius," sync_us=",bw_ref_us," capture_us=",bw_capture_us," worker_us=",bw_outcome["worker_us"]," verify_us=",bw_verify_us)
    var basic_stale: Dictionary=data.call("tf_capture_basic",Vector2(192,192),0,24.0,1.0,0.0)
    var basic_stale_key := Vector2i(768,768)
    var basic_stale_h := float(data.call("get_height",Vector3(192,0,192)))
    var basic_stale_write: Dictionary=data.call("tf_write_brush",{basic_stale_key:basic_stale_h+1.0})
    var basic_stale_rejected := not bool(data.call("tf_verify_basic_snapshot",basic_stale))
    var basic_stale_restore: Dictionary=data.call("tf_write_brush",{basic_stale_key:basic_stale_h})
    if not str(basic_stale_write["error"]).is_empty() or not str(basic_stale_restore["error"]).is_empty() or not basic_stale_rejected or not bool(data.call("tf_verify_basic_snapshot",basic_stale)):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: basic worker stale")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_BASIC_WORKER_STALE_OK")
    # Outside brush footprint, inside macro halo: must invalidate the result.
    var stale_snap: Dictionary = data.call("tf_capture_smooth",Vector2(center.x,center.z),24.0,6.0,1)
    var halo_key := Vector2i(roundi((center.x+27.0)/spacing),roundi(center.z/spacing))
    var halo_pos := Vector3(halo_key.x*spacing,0,halo_key.y*spacing)
    var halo_old := float(data.call("get_height",halo_pos))
    var altered: Dictionary = data.call("tf_write_brush",{halo_key:halo_old+1.0})
    var stale_rejected := not bool(data.call("tf_verify_smooth_snapshot",stale_snap))
    var halo_restore: Dictionary = data.call("tf_write_brush",{halo_key:halo_old})
    if not str(altered["error"]).is_empty() or not str(halo_restore["error"]).is_empty() or not stale_rejected or not bool(data.call("tf_verify_smooth_snapshot",stale_snap)):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: stale Smooth halo")
        get_tree().quit(1)
        return
    if smooth_worker.start(stale_snap)!=OK:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: smooth cancel dispatch")
        get_tree().quit(1)
        return
    smooth_worker.cancel()
    var canceled: Dictionary = {}
    var smooth_cancel_deadline := Time.get_ticks_msec()+10000
    while canceled.is_empty() and Time.get_ticks_msec()<smooth_cancel_deadline:
        await get_tree().process_frame
        canceled=smooth_worker.poll()
    if canceled.get("error","")!="Yumuşatma iptal edildi." or float(data.call("get_height",center))!=smooth_peak:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: smooth cancel")
        smooth_worker.shutdown()
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_ASYNC_SMOOTH_STALE_CANCEL_OK halo=true")
    # Multiple dependent dabs: compare sequential sync reference and actual
    # queue; undo must restore every modified height, not merely the center.
    var seq_a := Vector2(center.x,center.z)
    var seq_b := seq_a+Vector2(2.0,0.0)
    _brush.begin()
    var seq_err_a := _brush.dab(Vector3(seq_a.x,0,seq_a.y),2,10.0,6.0,true,1)
    var seq_err_b := _brush.dab(Vector3(seq_b.x,0,seq_b.y),2,10.0,6.0,true,1)
    var seq_expected := _brush.after.duplicate()
    var seq_originals := _brush.before.duplicate()
    _brush.end()
    if not seq_err_a.is_empty() or not seq_err_b.is_empty() or seq_expected.is_empty() or _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: sequential Smooth reference")
        get_tree().quit(1)
        return
    _tool_select.select(2)
    _on_tool_changed(2)
    _smooth_mode.select(1)
    _brush.begin()
    _corridor_tool=2
    _corridor_radius=10.0
    _corridor_power=6.0
    _stroke_active=true
    _begin_basic()
    _offer_basic(seq_a)
    _offer_basic(seq_b)
    var seq_deadline := Time.get_ticks_msec()+10000
    while (_stroke_sampler.pending_count()>0 or _brush.smooth_busy()) and Time.get_ticks_msec()<seq_deadline:
        await get_tree().process_frame
    _finish_stroke(true)
    if _stroke_active or _basic_dabs!=2 or _brush.history.is_empty() or _brush.history.back()["after"]!=seq_expected or _brush.history.back()["before"]!=seq_originals or _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: sequential async Smooth equality")
        get_tree().quit(1)
        return
    # Cancel in-flight live queue before polling; no new history or writes.
    var history_before := _brush.history.size()
    _brush.begin()
    _corridor_tool=2
    _corridor_radius=24.0
    _corridor_power=6.0
    _stroke_active=true
    _begin_basic()
    _offer_basic(seq_a)
    _pump_basic()
    var smooth_release := InputEventMouseButton.new()
    smooth_release.button_index=MOUSE_BUTTON_LEFT
    smooth_release.pressed=false
    _input(smooth_release)
    var queue_cancel_deadline := Time.get_ticks_msec()+10000
    while _brush.smooth_busy() and Time.get_ticks_msec()<queue_cancel_deadline:
        await get_tree().process_frame
    if _brush.smooth_busy() or _brush.history.size()!=history_before or float(data.call("get_height",center))!=smooth_peak:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: live Smooth cancellation")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_RELEASE_STOP_OK tool=2 pending=0 late_writes=0")
    print("NATIVE_EDITOR_SMOOTH_QUEUE_OK sequential=true undo=true cancel=true")
    # Live basic worker: exact sequential histories and release cancellation.
    for live_tool in [0,1,3]:
        var live_a := Vector2(center.x,center.z)
        var live_b := live_a+Vector2(5.0,0.0)
        var live_sampler = preload("res://addons/terraforge_native/native_stroke_sampler.gd").new()
        live_sampler.begin(24.0*0.2)
        live_sampler.offer(live_a)
        live_sampler.offer(live_b)
        live_a=live_sampler.take_next()
        var live_second: Vector2=live_sampler.take_next()
        _brush.begin()
        var sync_a := _brush.dab(Vector3(live_a.x,0,live_a.y),live_tool,24.0,1.0,true)
        var sync_b := _brush.dab(Vector3(live_second.x,0,live_second.y),live_tool,24.0,1.0,true)
        var live_expected := _brush.after.duplicate()
        var live_original := _brush.before.duplicate()
        _brush.end()
        if not sync_a.is_empty() or not sync_b.is_empty() or live_expected.is_empty() or _brush.undo()!="Native undo applied.":
            push_error("NATIVE_EDITOR_BRUSH_FAIL: live basic reference")
            get_tree().quit(1)
            return
        _brush.begin()
        _corridor_tool=live_tool
        _corridor_radius=24.0
        _corridor_power=1.0
        _stroke_active=true
        _begin_basic()
        _offer_basic(live_a)
        _offer_basic(live_b)
        _pump_basic()
        if not _brush.smooth_busy() or not _brush.after.is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: live basic dispatch writes early")
            get_tree().quit(1)
            return
        var live_deadline := Time.get_ticks_msec()+10000
        while (_stroke_sampler.pending_count()>0 or _brush.smooth_busy()) and Time.get_ticks_msec()<live_deadline:
            await get_tree().process_frame
        _finish_stroke(true)
        if _basic_dabs!=2 or _brush.history.is_empty() or _brush.history.back()["after"]!=live_expected or _brush.history.back()["before"]!=live_original or _brush.undo()!="Native undo applied.":
            push_error("NATIVE_EDITOR_BRUSH_FAIL: live basic exact sequential parity")
            get_tree().quit(1)
            return
        print("NATIVE_EDITOR_BASIC_LIVE_OK tool=",live_tool," max_pump_us=",_basic_max_us," capture_us=",_brush.last_smooth_capture_us," worker_us=",_brush.last_smooth_worker_us," verify_us=",_brush.last_smooth_verify_us," commit_us=",_brush.last_smooth_commit_us)
        var live_history := _brush.history.size()
        _brush.begin()
        _corridor_tool=live_tool
        _corridor_radius=24.0
        _corridor_power=1.0
        _stroke_active=true
        _begin_basic()
        _offer_basic(live_a)
        _pump_basic()
        var release_basic := InputEventScreenTouch.new()
        release_basic.index=7
        release_basic.pressed=false
        _touch_index=7
        _touch_session=true
        _input(release_basic)
        var live_cancel_deadline := Time.get_ticks_msec()+10000
        while _brush.smooth_busy() and Time.get_ticks_msec()<live_cancel_deadline:
            await get_tree().process_frame
        if _stroke_active or _brush.smooth_busy() or _stroke_sampler.pending_count()!=0 or _brush.history.size()!=live_history:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: live basic release")
            get_tree().quit(1)
            return
        for live_key: Vector2i in live_original:
            if float(data.call("get_height",Vector3(live_key.x*spacing,0,live_key.y*spacing)))!=float(live_original[live_key]):
                push_error("NATIVE_EDITOR_BRUSH_FAIL: live basic late height change")
                get_tree().quit(1)
                return
        print("NATIVE_EDITOR_BASIC_LIVE_RELEASE_OK tool=",live_tool," pending=0 late_writes=0")
    # R5c4a: press and release before any process frame. Exact one small
    # dab, then release must not change the committed result.
    for tap_tool in [0,1,3]:
        var tap_point := Vector2(center.x,center.z)
        _brush.begin()
        var tap_reference_error := _brush.dab(Vector3(tap_point.x,0,tap_point.y),tap_tool,2.0,1.0,true)
        var tap_expected := _brush.after.duplicate()
        var tap_original := _brush.before.duplicate()
        _brush.end()
        if not tap_reference_error.is_empty() or tap_expected.is_empty() or _brush.undo()!="Native undo applied.":
            push_error("NATIVE_EDITOR_BRUSH_FAIL: small tap reference")
            get_tree().quit(1)
            return
        _brush.begin()
        _corridor_tool=tap_tool
        _corridor_radius=2.0
        _corridor_power=1.0
        _stroke_active=true
        _begin_basic()
        _offer_basic(tap_point)
        var tap_start := Time.get_ticks_usec()
        _pump_first_small_tap()
        var tap_us := Time.get_ticks_usec()-tap_start
        if _basic_dabs!=1 or _stroke_sampler.pending_count()!=0 or _brush.after!=tap_expected:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: small tap immediate")
            get_tree().quit(1)
            return
        var tap_release := InputEventScreenTouch.new()
        tap_release.index=7
        tap_release.pressed=false
        _touch_session=true
        _touch_index=7
        _input(tap_release)
        for frame in range(3):
            await get_tree().process_frame
        if _stroke_active or _brush.history.back()["after"]!=tap_expected or _brush.history.back()["before"]!=tap_original:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: small tap history")
            get_tree().quit(1)
            return
        for tap_key: Vector2i in tap_expected:
            if float(data.call("get_height",Vector3(tap_key.x*spacing,0,tap_key.y*spacing)))!=float(tap_expected[tap_key]):
                push_error("NATIVE_EDITOR_BRUSH_FAIL: small tap late change")
                get_tree().quit(1)
                return
        if _brush.undo()!="Native undo applied.":
            push_error("NATIVE_EDITOR_BRUSH_FAIL: small tap undo")
            get_tree().quit(1)
            return
        print("NATIVE_EDITOR_SMALL_TAP_OK tool=",tap_tool," press_us=",tap_us," dabs=1 late_writes=0")
    # Larger basic and all Smooth must not synchronously apply on press.
    for tap_tool in [0,2]:
        _brush.begin()
        _corridor_tool=tap_tool
        _corridor_radius=24.0 if tap_tool==0 else 2.0
        _corridor_power=1.0
        _stroke_active=true
        _begin_basic()
        _offer_basic(Vector2(center.x,center.z))
        _pump_first_small_tap()
        if _basic_dabs!=0 or _stroke_sampler.pending_count()!=1 or _brush.smooth_busy() or not _brush.after.is_empty():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: small tap bound")
            get_tree().quit(1)
            return
        _finish_stroke(false)
    print("NATIVE_EDITOR_SMALL_TAP_BOUND_OK")
    # R5c6: deterministic policy gates. Existing sequential/undo/release
    # regressions cover the same shared live worker. Explicitly exercise
    # two pumps with chaining enabled/disabled against exact reference.
    if not _can_chain_basic(500,2500,1,true) or _can_chain_basic(2500,2500,1,true) or _can_chain_basic(1,2500,0,true) or _can_chain_basic(1,2500,1,false) or _can_chain_basic(1,0,1,true):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: worker chain policy")
        get_tree().quit(1)
        return
    var chain_a := Vector2(center.x,center.z)
    var chain_b := chain_a+Vector2(1.0,0.0)
    var chain_ref_after: Dictionary={}
    var chain_ref_before: Dictionary={}
    for chain_case in [0,1]:
        _brush.begin()
        _corridor_tool=2
        _corridor_radius=2.0
        _corridor_power=1.0
        _stroke_active=true
        _begin_basic()
        _offer_basic(chain_a)
        _offer_basic(chain_b)
        # Disable automatic plugin process while manually pumping to isolate
        # the scheduler; the worker itself remains a real thread.
        set_process(false)
        var chain_pumps := 0
        var chain_deadline := Time.get_ticks_msec()+10000
        while (_stroke_sampler.pending_count()>0 or _brush.smooth_busy()) and Time.get_ticks_msec()<chain_deadline:
            var previous_dabs := _basic_dabs
            _pump_basic(0 if chain_case==0 else 1000000)
            chain_pumps+=1
            if _basic_dabs-previous_dabs>1:
                set_process(true)
                push_error("NATIVE_EDITOR_BRUSH_FAIL: chain multiple commits")
                get_tree().quit(1)
                return
            await get_tree().process_frame
        set_process(true)
        _finish_stroke(true)
        if _basic_dabs!=3 or _brush.history.is_empty() or (_basic_chained_dispatches!=0 if chain_case==0 else _basic_chained_dispatches!=2):
            push_error("NATIVE_EDITOR_BRUSH_FAIL: chain count")
            get_tree().quit(1)
            return
        var chain_action: Dictionary=_brush.history.back()
        if chain_case==0:
            chain_ref_after=chain_action["after"].duplicate()
            chain_ref_before=chain_action["before"].duplicate()
        elif chain_action["after"]!=chain_ref_after or chain_action["before"]!=chain_ref_before:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: chain exact history parity")
            get_tree().quit(1)
            return
        if _brush.undo()!="Native undo applied.":
            push_error("NATIVE_EDITOR_BRUSH_FAIL: chain undo")
            get_tree().quit(1)
            return
        print("NATIVE_EDITOR_WORKER_CHAIN_OK case=",chain_case," chained=",_basic_chained_dispatches," pumps=",chain_pumps," max_pump_us=",_basic_max_us)
    # Same ray/terrain on both pickers: exact Vector3 parity, including sky,
    # outside inward, outside outward, seams and the vertical shortcut.
    var ray_cases := [
        [Vector3(64,80,64),Vector3.DOWN],
        [Vector3(64,80,64),Vector3(0.3,-1,0.2)],
        [Vector3(64,80,64),Vector3(1,0.3,0)],
        [Vector3(-30,50,64),Vector3(1,-0.5,0)],
        [Vector3(-30,50,64),Vector3(-1,-0.5,0)],
        [Vector3(128,50,128),Vector3(-0.2,-1,0.3)],
        [Vector3(64,-5,64),Vector3(0.3,-1,0.2)],
        [Vector3(1000,80,1000),Vector3(1,0,1)],
        [Vector3(64,80,64),Vector3.UP]
    ]
    for ray_case in range(ray_cases.size()):
        var ray_origin: Vector3=ray_cases[ray_case][0]
        var ray_dir: Vector3=ray_cases[ray_case][1]
        var legacy_times: Array[int]=[]
        var broad_times: Array[int]=[]
        for repetition in range(5):
            var legacy_hit: Vector3
            var broad_hit: Vector3
            for broad in ([false,true] if repetition%2==0 else [true,false]):
                var ray_start := Time.get_ticks_usec()
                if broad:
                    broad_hit=data.call("tf_pick_brush",ray_origin,ray_dir)
                    broad_times.append(Time.get_ticks_usec()-ray_start)
                else:
                    legacy_hit=_active.call("get_intersection",ray_origin,ray_dir,false)
                    legacy_times.append(Time.get_ticks_usec()-ray_start)
            if legacy_hit!=broad_hit:
                push_error("NATIVE_EDITOR_BRUSH_FAIL: ray broadphase parity "+str(ray_case)+" "+str(legacy_hit)+" "+str(broad_hit))
                get_tree().quit(1)
                return
        legacy_times.sort()
        broad_times.sort()
        print("NATIVE_EDITOR_RAY_BROAD_OK case=",ray_case," legacy_us=",legacy_times[2]," broad_us=",broad_times[2])
    # Real shared ray path: vertical hit, oblique hit and sky miss; compare
    # measured CPU timings, no assumption about mobile GPU or frame budget.
    _start_drop_trace()
    var ray_probe: Array = []
    for direction in [Vector3.DOWN,Vector3(0.3,-1,0.2),Vector3(1,0.3,0)]:
        var ray_times: Array[int]=[]
        for repeat in range(5):
            var ray_started := Time.get_ticks_usec()
            _trace_ray(Vector3(64,80,64),direction)
            ray_times.append(Time.get_ticks_usec()-ray_started)
        ray_times.sort()
        ray_probe.append(ray_times[2])
    var probe_plan: Dictionary=data.call("tf_plan_brush",Vector2(192,192),0,2.0,1.0,0.0)
    _brush.begin()
    var probe_error := _brush.dab(Vector3(192,0,192),0,2.0,1.0)
    _brush.end()
    if not probe_error.is_empty() or _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: drop trace write")
        get_tree().quit(1)
        return
    for frame in range(3):
        await get_tree().process_frame
    # Exercise actual dispatch/poll phases and intentional cancellation in
    # schema 2, while retaining the legacy ray/write column positions.
    _brush.begin()
    _corridor_tool=0
    _corridor_radius=24.0
    _corridor_power=1.0
    _stroke_active=true
    _begin_basic()
    _offer_basic(Vector2(192,192))
    _pump_basic()
    var phase_deadline := Time.get_ticks_msec()+10000
    while _brush.smooth_busy() and Time.get_ticks_msec()<phase_deadline:
        await get_tree().process_frame
    if _brush.smooth_busy() or _basic_dabs!=1:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: trace worker phase")
        get_tree().quit(1)
        return
    _offer_basic(Vector2(198,192))
    _finish_stroke(false)
    if _brush.undo()!="Native undo applied.":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: trace worker undo")
        get_tree().quit(1)
        return
    for frame in range(2):
        await get_tree().process_frame
    var trace_path := _stop_drop_trace()
    var trace_data: Variant=JSON.parse_string(FileAccess.get_file_as_string(trace_path)) if not trace_path.is_empty() else null
    if not trace_data is Dictionary or trace_data["rows"].size()<2 or trace_data["columns"].size()!=DROP_COLUMNS.size():
        push_error("NATIVE_EDITOR_BRUSH_FAIL: drop trace export")
        get_tree().quit(1)
        return
    var total_rays := 0
    var total_writes := 0
    var total_dispatch := 0
    var total_commit := 0
    var total_cancel := 0
    for trace_row in trace_data["rows"]:
        if trace_row.size()!=DROP_COLUMNS.size():
            push_error("NATIVE_EDITOR_BRUSH_FAIL: trace row width")
            get_tree().quit(1)
            return
        total_dispatch+=int(trace_row[26])
        total_cancel+=int(trace_row[31])
        total_commit+=int(trace_row[36])
        total_rays+=int(trace_row[5])
        total_writes+=int(trace_row[11])
    if total_rays!=15 or total_writes<4 or total_dispatch<=0 or total_commit<=0 or total_cancel<=0 or int(trace_data["meta"]["schema"])!=3:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: drop trace counters")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_DROP_PHASE_OK dispatch_us=",total_dispatch," commit_us=",total_commit," canceled=",total_cancel)
    print("NATIVE_EDITOR_DROP_TRACE_OK rays=",total_rays," writes=",total_writes," ray_median_us=",ray_probe)
    var previous_data_id: int = data.get_instance_id()
    var previous_directory := str(_active.get("data_directory"))
    # A second unique material must stay at slot 1, not overwrite slot 0.
    var tf_second_result: String=preload("res://addons/terraforge_native/material_slot.gd").apply(_active,"vegetation","sparse_grass",2.0,1.0,0.0)
    var tf_persistent_assets: Object=_active.get("assets")
    var tf_persistent_material: Object=_active.get("material")
    if not tf_second_result.is_empty() or int(tf_persistent_assets.call("get_texture_count"))!=2 or str(tf_persistent_assets.call("get_texture_asset",0).call("get_asset_name"))!="TF:damp_beach_sand" or str(tf_persistent_assets.call("get_texture_asset",1).call("get_asset_name"))!="TF:sparse_grass":
        push_error("NATIVE_EDITOR_BRUSH_FAIL: second material stable slot "+tf_second_result)
        get_tree().quit(1)
        return
    _clear_material_preview()
    tf_persistent_material.call("set_shader_param","tf_control_paint_enabled",true)
    var tf_persistent_cells: Array[Vector2i]=[Vector2i(511,256),Vector2i(512,256)]
    var tf_persistent_plan: Dictionary=preload("res://addons/terraforge_native/control_paint.gd").plan(_active,tf_persistent_cells,1)
    if tf_persistent_plan.size()!=2 or not preload("res://addons/terraforge_native/control_paint.gd").apply(_active,tf_persistent_plan):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: persistent slot1 paint")
        get_tree().quit(1)
        return
    if not _ci_auto_slope_paint(_active):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: auto slope paint")
        get_tree().quit(1)
        return
    if not _ci_auto_paint_live(_active):
        push_error("NATIVE_EDITOR_BRUSH_FAIL: auto paint live")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_CONTROL_PERSIST_READY slots=2 seam=true")
    _save_active()
    if not _raw_status.begins_with("Terrain and scene saved;") or _brush.last_snapshot_path.is_empty() or str(_active.get("data_directory"))!=previous_directory or _active.get("data").get_instance_id()!=previous_data_id:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: panel save / live data identity: "+_status.text)
        get_tree().quit(1)
        return
    var scene_bytes := FileAccess.get_file_as_bytes("res://terraforge_workspace.tscn").size()
    var saved_region_path := str(_active.get("data_directory")).path_join("terrain3d_00_00.res")
    var saved_region := ResourceLoader.load(saved_region_path,"Terrain3DRegion",ResourceLoader.CACHE_MODE_IGNORE)
    if scene_bytes>262144 or saved_region==null:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: scene storage "+str(scene_bytes))
        get_tree().quit(1)
        return
    var saved_height: Image = saved_region.call("get_height_map")
    if saved_height==null or saved_height.get_format()!=Image.FORMAT_RF or absf(saved_height.get_pixel(256,256).r-13.25)>0.00001:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: persisted RF height")
        get_tree().quit(1)
        return
    print("NATIVE_EDITOR_EXTERNAL_STORAGE_OK scene_bytes=",scene_bytes)
    print("NATIVE_EDITOR_SNAPSHOT_OK regions=16 no_reload=true")
    get_tree().quit(0)

func _ci_verify_reopened() -> void:
    var root := get_editor_interface().get_edited_scene_root()
    var nodes: Array[Node3D] = []
    _find_workspaces(root,nodes)
    if nodes.size()!=1:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: reopened workspace missing")
        get_tree().quit(1)
        return
    var terrain := nodes[0]
    var data: Object = terrain.get("data")
    if data==null or int(data.call("get_region_count"))!=16:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: reopened region count")
        get_tree().quit(1)
        return
    for probe in [[Vector3(64,0,64),13.25],[Vector3(128,0,64),2.0],[Vector3(448,0,448),7.0]]:
        if absf(float(data.call("get_height",probe[0]))-float(probe[1]))>0.00001:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: reopened height "+str(probe))
            get_tree().quit(1)
            return
    var live_folder := str(terrain.get("data_directory"))
    var backup_dirs := DirAccess.get_directories_at("res://terraforge_data/backups")
    if backup_dirs.size()!=1:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: backup count")
        get_tree().quit(1)
        return
    var backup_folder := "res://terraforge_data/backups".path_join(backup_dirs[0])
    var manifest := JSON.parse_string(FileAccess.get_file_as_string(backup_folder.path_join("snapshot.json"))) as Dictionary
    if not manifest.has("regions") or manifest["regions"].size()!=16:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: backup manifest")
        get_tree().quit(1)
        return
    var verifier := Brush.new()
    for entry in manifest["regions"]:
        var loc := Vector2i(int(entry["x"]),int(entry["z"]))
        var live: Resource = data.call("get_region",loc)
        var backup_path := backup_folder.path_join(str(entry["file"]))
        var backup := ResourceLoader.load(backup_path,"Terrain3DRegion",ResourceLoader.CACHE_MODE_IGNORE)
        var disk := ResourceLoader.load(live_folder.path_join(str(entry["file"])),"Terrain3DRegion",ResourceLoader.CACHE_MODE_IGNORE)
        if live==null or backup==null or disk==null or FileAccess.get_sha256(backup_path)!=entry["sha256"] or verifier._map_hashes(live)!=verifier._map_hashes(backup) or verifier._map_hashes(disk)!=verifier._map_hashes(backup):
            push_error("NATIVE_EDITOR_BRUSH_FAIL: reopened map hash mismatch "+str(loc))
            get_tree().quit(1)
            return
    var tf_reopened_assets: Object=terrain.get("assets")
    var tf_reopened_material: Object=terrain.get("material")
    if tf_reopened_assets==null or int(tf_reopened_assets.call("get_texture_count"))!=2 or str(tf_reopened_assets.call("get_texture_asset",0).call("get_asset_name"))!="TF:damp_beach_sand" or str(tf_reopened_assets.call("get_texture_asset",1).call("get_asset_name"))!="TF:sparse_grass" or not bool(tf_reopened_material.call("get_shader_param","tf_control_paint_enabled")) or int(tf_reopened_material.call("get_shader_param","tf_active_material_count"))!=2 or int(tf_reopened_material.call("get_shader_param","tf_pbr_preview_slot"))!=-1:
        push_error("NATIVE_EDITOR_BRUSH_FAIL: reopened native assets or shader state")
        get_tree().quit(1)
        return
    for tf_pos: Vector3 in [Vector3(127.75,0,64),Vector3(128,0,64)]:
        if bool(data.call("get_control_auto",tf_pos)) or int(data.call("get_control_base_id",tf_pos))!=1 or int(data.call("get_control_overlay_id",tf_pos))!=1:
            push_error("NATIVE_EDITOR_BRUSH_FAIL: reopened material control seam")
            get_tree().quit(1)
            return
    print("NATIVE_EDITOR_CONTROL_PERSIST_OK slots=2 seam=true preview_off=true")
    print("NATIVE_EDITOR_REOPEN_OK regions=16 exact_height_samples=4194304 maps_match=true")
    get_tree().quit(0)

func _ci_triplanar_pixels(terrain: Node3D, material: Object) -> bool:
    var data: Object=terrain.get("data")
    # A bounded actual heightfield ramp, then restore every original sample.
    var old: Dictionary={}
    for z in range(248,265):
        for x in range(248,265):
            var pos:=Vector3(x*.25,0,z*.25)
            old[Vector2i(x,z)]=float(data.call("get_height",pos))
    var vp:=SubViewport.new()
    vp.size=Vector2i(256,256)
    vp.world_3d=terrain.get_world_3d()
    vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    add_child(vp)
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.size=1.0
    cam.position=Vector3(64.6,3,65.2)
    vp.add_child(cam)
    cam.look_at(Vector3(64,0,64),Vector3.UP)
    cam.current=true
    terrain.call("set_camera",cam)
    material.call("set_shader_param","tf_pbr_debug_channel",1)
    var captures: Array[Image]=[]
    for slope: bool in [false,true]:
        for key: Vector2i in old:
            var h:=float(key.x-256)*0.5 if slope else 0.0
            data.call("set_height",Vector3(key.x*.25,0,key.y*.25),h)
        data.call("update_maps",0,true,false)
        for enabled: bool in [false,true]:
            material.call("set_shader_param","tf_triplanar_enabled",enabled)
            for frame in range(6):
                await RenderingServer.frame_post_draw
            var im:=vp.get_texture().get_image()
            if im==null:
                break
            captures.append(im)
            var output:=OS.get_environment("TF_TRIPLANAR_DIR")
            if not output.is_empty():
                DirAccess.make_dir_recursive_absolute(output)
                im.save_png(output.path_join("slope_%s_tri_%s.png"%[str(slope),str(enabled)]))
    for key: Vector2i in old:
        data.call("set_height",Vector3(key.x*.25,0,key.y*.25),old[key])
    data.call("update_maps",0,true,false)
    material.call("set_shader_param","tf_triplanar_enabled",false)
    material.call("set_shader_param","tf_pbr_debug_channel",0)
    var editor_view:=get_editor_interface().get_editor_viewport_3d(0)
    if editor_view!=null and editor_view.get_camera_3d()!=null:
        terrain.call("set_camera",editor_view.get_camera_3d())
    vp.queue_free()
    if captures.size()!=4:
        return false
    var flat:=_ci_tri_delta(captures[0],captures[1])
    var slope_delta:=_ci_tri_delta(captures[2],captures[3])
    print("TF_TRIPLANAR_PIXELS flat_delta=",flat," slope_delta=",slope_delta)
    if flat>0.0001 or slope_delta<0.001:
        return false
    print("NATIVE_EDITOR_TRIPLANAR_OK flat_exact=true slope_changed=true restored=true")
    return true

func _ci_tri_delta(a: Image,b: Image) -> float:
    var sum:=0.0
    for y in range(64,192):
        for x in range(64,192):
            var ca:=a.get_pixel(x,y)
            var cb:=b.get_pixel(x,y)
            sum+=absf(ca.r-cb.r)+absf(ca.g-cb.g)+absf(ca.b-cb.b)
    return sum/(128.0*128.0*3.0)

func _ci_pbr_skip_pixels(terrain: Node3D, material: Object) -> bool:
    var vp:=SubViewport.new()
    vp.size=Vector2i(256,256)
    vp.world_3d=terrain.get_world_3d()
    vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    add_child(vp)
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.position=Vector3(100,5,100)
    cam.size=1.0
    vp.add_child(cam)
    cam.look_at(Vector3(100,0,100),Vector3.FORWARD)
    cam.current=true
    terrain.call("set_camera",cam)
    var images: Array[Image]=[]
    var original_slot:=int(material.call("get_shader_param","tf_pbr_preview_slot"))
    for mode: int in [0,1,2,3,4]:
        material.call("set_shader_param","tf_pbr_debug_channel",mode)
        for enabled: bool in [false,true]:
            material.call("set_shader_param","tf_exact_pbr_skip",enabled)
            for frame in range(5):
                await RenderingServer.frame_post_draw
            images.append(vp.get_texture().get_image())
    # Check the non-PBR path too.
    material.call("set_shader_param","tf_pbr_preview_slot",-1)
    material.call("set_shader_param","tf_pbr_debug_channel",0)
    for enabled: bool in [false,true]:
        material.call("set_shader_param","tf_exact_pbr_skip",enabled)
        for frame in range(5):
            await RenderingServer.frame_post_draw
        images.append(vp.get_texture().get_image())
    var parity:=true
    for i in range(0,images.size(),2):
        if images[i]==null or images[i+1]==null or images[i].get_data()!=images[i+1].get_data():
            parity=false
    # Far footprint: reference no relief vs faded relief should match.
    material.call("set_shader_param","tf_pbr_preview_slot",original_slot)
    material.call("set_shader_param","tf_exact_pbr_skip",true)
    cam.position=Vector3(100,100,100)
    cam.size=64.0
    var far: Array[Image]=[]
    for strength: float in [0.0,0.05]:
        material.call("set_shader_param","tf_relief_footprint_fade",true)
        material.call("set_shader_param","tf_pbr_relief",strength)
        for frame in range(5):
            await RenderingServer.frame_post_draw
        far.append(vp.get_texture().get_image())
    var far_exact:=far[0]!=null and far[1]!=null and far[0].get_data()==far[1].get_data()
    material.call("set_shader_param","tf_pbr_relief",0.015)
    material.call("set_shader_param","tf_relief_footprint_fade",false)
    material.call("set_shader_param","tf_exact_pbr_skip",false)
    var view:=get_editor_interface().get_editor_viewport_3d(0)
    if view!=null and view.get_camera_3d()!=null:
        terrain.call("set_camera",view.get_camera_3d())
    vp.queue_free()
    print("TF_PBR_SKIP_PIXELS pairs=6 exact=",parity," far_relief_exact=",far_exact)
    if not parity or not far_exact:
        return false
    print("NATIVE_EDITOR_PBR_SKIP_OK")
    return true

func _ci_auto_slope_paint(terrain: Node3D) -> bool:
    var auto_paint=preload("res://addons/terraforge_native/auto_slope_paint.gd")
    var solid=preload("res://addons/terraforge_native/control_paint.gd")
    var data: Object=terrain.get("data")
    var flat:=Vector2i(400,400)
    var slope:=Vector2i(420,400)
    var manual:=Vector2i(440,400)
    var high:=Vector2i(460,400)
    var cells: Array[Vector2i]=[flat,slope,manual,high,Vector2i(-9999,-9999)]
    var original: Dictionary={}
    var original_words: Dictionary={}
    for center in [flat,slope,manual,high]:
        var key: Vector2i=center
        var pos:=Vector3(key.x*.25,0,key.y*.25)
        original_words[key]=int(data.call("get_control",pos))
        data.call("set_control",pos,0 if key==manual else 1)
        for z in range(-1,2):
            for x in range(-1,2):
                var k:=key+Vector2i(x,z)
                var p:=Vector3(k.x*.25,0,k.y*.25)
                original[k]=float(data.call("get_height",p))
                var height:=12.0 if key==high else (float(x)*.5 if key==slope else 0.0)
                data.call("set_height",p,height)
    data.call("update_maps",0,true,false)
    data.call("update_maps",1,true,false)
    var rules: Array[Dictionary]=[
        {"slot":1,"min_h":-100.0,"max_h":100.0,"min_slope":45.0,"max_slope":90.0},
        {"slot":1,"min_h":10.0,"max_h":100.0,"min_slope":0.0,"max_slope":90.0},
        {"slot":0,"min_h":-100.0,"max_h":100.0,"min_slope":0.0,"max_slope":90.0}]
    var result: Dictionary=auto_paint.plan(terrain,cells,rules)
    var delta: Dictionary=result["changes"]
    var good: bool=result["ok"] and delta.size()==3 and not delta.has(manual) and delta.has(flat) and delta.has(slope) and delta.has(high)
    if good:
        good=((int(delta[flat][1])>>27)&31)==0 and ((int(delta[slope][1])>>27)&31)==1 and ((int(delta[high][1])>>27)&31)==1
    if good:
        good=solid.apply(terrain,delta) and solid.apply(terrain,delta,true)
    for key: Vector2i in original:
        data.call("set_height",Vector3(key.x*.25,0,key.y*.25),original[key])
    for key: Vector2i in original_words:
        data.call("set_control",Vector3(key.x*.25,0,key.y*.25),original_words[key])
    data.call("update_maps",0,true,false)
    data.call("update_maps",1,true,false)
    if good:
        print("NATIVE_EDITOR_AUTO_PAINT_OK flat=true steep=true height=true manual_preserved=true missing_skipped=true undo=true")
    return good

func _ci_auto_paint_live(terrain: Node3D) -> bool:
    var data: Object=terrain.get("data")
    var pos:=Vector3(100,0,100)
    var original:=int(data.call("get_control",pos))
    data.call("set_control",pos,1)
    data.call("update_maps",1,true,false)
    _paint_slot=1
    _tool_select.select(10)
    _corridor_tool=10
    _corridor_radius=.5
    _stroke_active=true
    _material_browser.auto_min_h.value=-10000
    _material_browser.auto_max_h.value=10000
    _material_browser.auto_min_slope.value=0
    _material_browser.auto_max_slope.value=90
    _material_browser.auto_preserve.button_pressed=true
    if not _begin_paint():
        _finish_stroke()
        return false
    _stroke_sampler.offer(Vector2(100,100))
    _pump_paint()
    _stroke_sampler.offer(Vector2(110,110))
    var late:=int(data.call("get_control",Vector3(110,0,110)))
    _finish_stroke(true)
    _pump_paint()
    var good:=((int(data.call("get_control",pos))>>27)&31)==1 and int(data.call("get_control",Vector3(110,0,110)))==late
    _paint_undo_redo(true)
    good=good and int(data.call("get_control",pos))==1
    data.call("set_control",pos,original)
    data.call("update_maps",1,true,false)
    _tool_select.select(0)
    if good:
        print("NATIVE_EDITOR_AUTO_PAINT_LIVE_OK rule_snapshot=true release=true undo=true")
    return good

func _ci_material_sphere(terrain: Node3D, material: Object, assets: Object) -> bool:
    var browser=_material_browser
    var before_count:=int(assets.call("get_texture_count"))
    var before_slot:=int(material.call("get_shader_param","tf_pbr_preview_slot"))
    var before_relief:=float(material.call("get_shader_param","tf_pbr_relief"))
    # Test the real visible popup, not a hidden window with a disabled render target.
    _show_material_browser()
    browser.tabs.current_tab=1
    browser.open_sphere()
    var studio=browser.studio
    if studio.packed.size()!=2 or studio.viewport.world_3d==terrain.get_world_3d():
        print("TF_SPHERE_DIAG invalid source or isolation packed=",studio.packed.size())
        _material_popup.hide()
        return false
    browser._toggle_preview_size()
    if browser.tabs.visible or not browser.studio.visible:
        print("TF_SPHERE_DIAG expand failed")
        return false
    browser._toggle_preview_size()
    if not browser.tabs.visible:
        return false
    browser.reset_material_defaults()
    if not is_equal_approx(browser.relief_box.value,0.035) or not is_equal_approx(browser.relief_box.max_value,0.20):
        return false
    browser.relief_box.value=0.20
    if not is_equal_approx(float(studio.surface.get_shader_parameter("height_strength")),0.20):
        return false
    _set_material_preview_channel(0,0.20)
    if not is_equal_approx(float(material.call("get_shader_param","tf_pbr_relief")),0.20):
        return false
    _set_material_preview_channel(0,before_relief)
    browser.relief_box.set_value_no_signal(before_relief)
    browser.channel_select.select(2)
    browser.map_boxes["normal"].button_pressed=true
    browser.refresh_sphere()
    studio.set_value("use_normal",true)
    for frame in range(8):
        await get_tree().process_frame
        studio.redraw()
        await RenderingServer.frame_post_draw
    var a: Image=studio.viewport.get_texture().get_image()
    browser.map_boxes["normal"].button_pressed=false
    for frame in range(8):
        await get_tree().process_frame
        studio.redraw()
        await RenderingServer.frame_post_draw
    var b: Image=studio.viewport.get_texture().get_image()
    var valid: bool=a!=null and b!=null and not a.is_empty() and not b.is_empty()
    var changed: bool=valid and a.get_data()!=b.get_data()
    var draft_guard: bool=not browser.draft_can_apply()
    var isolated: bool=int(assets.call("get_texture_count"))==before_count and int(material.call("get_shader_param","tf_pbr_preview_slot"))==before_slot and float(material.call("get_shader_param","tf_pbr_relief"))==before_relief
    var good: bool=changed and draft_guard and isolated and studio.viewport.size==Vector2i(512,512)
    print("TF_SPHERE_DIAG valid=",valid," changed=",changed," guard=",draft_guard," isolated=",isolated," size=",studio.viewport.size," visible=",studio.is_visible_in_tree()," normal=",studio.surface.get_shader_parameter("use_normal")," channel=",studio.surface.get_shader_parameter("channel"))
    var output:=OS.get_environment("TF_MATERIAL_UI_DIR")
    if valid and not output.is_empty():
        DirAccess.make_dir_recursive_absolute(output)
        a.save_png(output.path_join("sphere_normal_on.png"))
        b.save_png(output.path_join("sphere_normal_off.png"))
    browser._reset_maps()
    browser.channel_select.select(0)
    browser.refresh_sphere()
    _material_popup.hide()
    browser.clear_preview()
    if good:
        print("NATIVE_EDITOR_SPHERE_OK isolated=true normal_toggle_pixels=true draft_guard=true expand=true relief_range=true")
    return good

# Diagnostic only: no viewport settings or renderer quality changed. Identify
# transient tiny render targets around the reproducible failing phase.
func _ci_render_viewports(phase: String) -> void:
    var stack: Array[Node]=[get_tree().root]
    var rows: Array[String]=[]
    while not stack.is_empty():
        var n: Node=stack.pop_back()
        for child in n.get_children(true):
            stack.append(child)
        if n is SubViewport:
            var vp:=n as SubViewport
            var cam:=vp.get_camera_3d()
            if cam!=null and not vp.disable_3d:
                rows.append("%s size=%s scale=%.3f update=%d glow=%s"%[str(vp.get_path()),str(vp.size),vp.scaling_3d_scale,vp.render_target_update_mode,str(cam.environment.glow_enabled) if cam.environment!=null else "world"])
    print("TF_RENDER_VIEWPORT_TRACE ",phase," ",rows)
