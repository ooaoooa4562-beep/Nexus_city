extends Control
const Atlas = preload("res://world/atlas.gd")
const DARK := Color("102a32")
const INK := Color("e3eee6")
const MINT := Color("70e5cb")
const ORANGE := Color("ffb478")
var game
var page := "boot"
var panel: PanelContainer
var rows: VBoxContainer
var marker := ""
var note := ""
var note_time := 0.0
var stick := Vector2.ZERO
var stick_id := -1
var look_id := -1
var run_touch := false
var touch := false
var face: Font
var redraw_clock := 0.0
var pad_center := Vector2.ZERO
var scale_ui := 1.0
var map_box := Rect2()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	face=ThemeDB.fallback_font
	touch=DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	resized.connect(_layout)
	panel=PanelContainer.new()
	add_child(panel)
	var theme_box:=StyleBoxFlat.new()
	theme_box.bg_color=Color(.034,.095,.115,.96)
	theme_box.border_color=MINT
	theme_box.border_width_left=4
	theme_box.content_margin_left=24
	theme_box.content_margin_right=24
	theme_box.content_margin_top=18
	theme_box.content_margin_bottom=18
	panel.add_theme_stylebox_override("panel",theme_box)
	var scroller:=ScrollContainer.new()
	scroller.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroller)
	rows=VBoxContainer.new()
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",7)
	scroller.add_child(rows)
	_layout()

func _layout() -> void:
	if not panel: return
	var width:=minf(425,size.x*.49)
	panel.position=Vector2(maxf(20,size.x*.055),maxf(14,size.y*.085))
	panel.size=Vector2(width,size.y-panel.position.y*2)
	scale_ui=clampf(minf(size.x/1152.0,size.y/648.0),.65,1.35)
	pad_center=Vector2(112,size.y/scale_ui-108)*scale_ui
	queue_redraw()

func caption(s: String, px:=18, col:=INK) -> void:
	var label:=Label.new()
	label.text=s
	label.add_theme_color_override("font_color",col)
	label.add_theme_font_size_override("font_size",px)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(label)

func button(s: String, cb: Callable) -> Button:
	var b:=Button.new()
	b.text=s
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y=40
	b.add_theme_font_size_override("font_size",18)
	for mode in ["normal","hover","pressed","focus"]:
		var style:=StyleBoxFlat.new()
		style.bg_color=Color("23444a") if mode=="normal" else Color("3a6668")
		style.content_margin_left=12
		b.add_theme_stylebox_override(mode,style)
	b.pressed.connect(cb)
	rows.add_child(b)
	return b

func show_page(id: String) -> void:
	page=id
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	panel.visible=not id.is_empty()
	stick_id=-1
	pedal_id=-1
	pedal=0.0
	look_id=-1
	stick=Vector2.ZERO
	run_touch=false
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if id.is_empty() and not touch else Input.MOUSE_MODE_VISIBLE
	game.sounds.loops(false,0,false)
	if id=="": return
	caption("N X   /   PORT RADIO   •   91.6 FM",15,MINT)
	match id:
		"main":
			caption("NEXUS CITY",47)
			caption("ЧАСТОТА ПРИЛИВА",20,ORANGE)
			caption("В старом порту замолкают передатчики. У курьера «Волны» остался один рейс до выхода в эфир.",18)
			if game.has_save(): button("Продолжить смену",func(): game.start_game(true))
			button("Начать новую смену",func(): show_page("confirm") if game.has_save() else game.start_game(false))
			button("Мультиплеер",func(): show_page("online"))
			button("Настройки",func(): show_page("settings"))
			button("Управление",func(): show_page("help"))
			button("Об игре",func(): show_page("credits"))
			if not OS.has_feature("mobile"): button("Выйти",func(): get_tree().quit())
		"online":
			caption("NEXUS ONLINE",32)
			caption("Создайте приватную комнату или введите код друга.")
			var field := LineEdit.new()
			field.placeholder_text="12 символов кода"
			field.max_length=12
			field.text=game.online.code
			rows.add_child(field)
			button("Создать комнату",func(): field.text=Crypto.new().generate_random_bytes(6).hex_encode().to_upper())
			button("Копировать код",func(): DisplayServer.clipboard_set(field.text))
			button("Войти",func():
				var room_code := field.text
				if not game.playing: game.start_game(game.has_save())
				game.online.connect_room(room_code)
				show_page(""))
			button("Отключиться",func(): game.online.disconnect_room(); show_page("pause" if game.playing else "main"))
			button("Назад",func(): show_page("pause" if game.playing else "main"))
		"credits":
			caption("NEXUS CITY",36)
			caption("Частота прилива   /   "+str(ProjectSettings.get_setting("application/config/version")),19,ORANGE)
			caption("Город, сюжет, модели, текстура фасадов и звук созданы для этой игры.")
			button("Вернуться",func(): show_page("main"))
			caption("Godot Engine",22,MINT)
			caption(Engine.get_license_text(),14)
		"confirm":
			caption("Новая смена",32)
			caption("Начало новой истории заменит текущее сохранение.")
			button("Начать сначала",func(): game.start_game(false))
			button("Назад",func(): show_page("main"))
		"pause":
			caption("Пауза",36)
			button("В город",func(): show_page(""))
			button("Карта и GPS",func(): show_page("map"))
			button("Сумка курьера",func(): show_page("bag"))
			button("Настройки",func(): show_page("settings"))
			button("Управление",func(): show_page("help"))
			button("Сохранить и выйти в меню",func(): game.leave_to_menu())
		"help":
			caption("Управление",32)
			caption("WASD / стрелки — ходьба и вождение\nМышь — обзор  •  Shift — бег\nE — двери, стойки и поручения\nF — сесть в машину или выйти\nC — вид; V — удар  •  ЛКМ — импульс\nПробел — ручной тормоз / прыжок\nM — карта  •  I — сумка  •  Esc — пауза")
			caption("На сенсорном экране тяните левый круг для движения и правую половину экрана для обзора. Дальнее отклонение джойстика включает бег.",16,MINT)
			button("Назад",func(): show_page("pause" if game.playing else "main"))
		"settings":
			caption("Настройки",32)
			for opt in [["quality","Дальность",["Близко","Средне","Далеко"]],["resolution","Масштаб 3D",["65 %","80 %","100 %"]],["shadows","Тени",["Выкл","Вкл"]],["effects","Осадки",["Выкл","Вкл"]],["sound","Звук",["Выкл","Вкл"]]]:
				button("%s   ‹  %s  ›"%[opt[1],opt[2][int(game.options[opt[0]])]],func(): game.cycle_option(opt[0],opt[2].size()); show_page("settings"))
			button("Назад",func(): show_page("pause" if game.playing else "main"))
		"map":
			caption("Атлас порта",32)
			caption("Выберите адрес. Бирюзовая линия ведёт по уличной сети.",16,MINT)
			button("К текущей задаче",func(): game.gps=""; show_page(""))
			for place in Atlas.PLACES:
				button(Atlas.PLACES[place][1],func(): game.gps=place; show_page(""))
			button("Закрыть карту",func(): show_page(""))
		"bag":
			caption("Сумка курьера",32)
			caption("Баланс   %d ₦"%game.money,22,ORANGE)
			caption("Аптечки × %d   •   Вставки × %d"%[game.kits,game.fuses])
			caption(game.cargo_text())
			button("Использовать аптечку",func(): game.heal(); show_page("bag"))
			if game.story.side>=0: caption("Заказ: "+str(game.story.CONTRACTS[game.story.side][0]))
			button("В город",func(): show_page(""))
		"counter":
			caption(Atlas.room_name(game.world.interior),26)
			if not Atlas.PLACES.has(game.world.interior):
				button("Осмотреть помещение",func(): toast("Вы осмотрели помещение."); show_page(""))
			if game.world.interior=="shop":
				button("Плавкая вставка   35 ₦",func(): game.buy("fuse"); show_page("counter"))
				button("Аптечка   40 ₦",func(): game.buy("kit"); show_page("counter"))
			if game.world.interior=="armory":
				if game.pulse_upgrade: caption("Импульсный модуль установлен.")
				else: button("Импульсный модуль   120 ₦",func(): game.buy_pulse_upgrade(); show_page("counter"))
			if game.world.interior=="dealer":
				for kind in [0,4,5,6,7,8]:
					var price: int = [180,200,250,0,320,850,460,350,240][kind]
					button("%s   %d ₦"%[game.last_car.NAMES[kind],price],func(): game.purchase_car(kind,price); show_page("counter"))
			if game.world.interior=="garage":
				button("Ремонт последней машины   65 ₦",func(): game.repair(); show_page("counter"))
			for i in game.story.CONTRACTS.size():
				var job: Array=game.story.CONTRACTS[i]
				if job[1]==game.world.interior and game.story.side<0:
					button("%s   +%d ₦"%[job[0],job[3]],func(): game.accept_job(i); show_page(""))
			if game.story.side>=0 and game.story.CONTRACTS[game.story.side][2]==game.world.interior:
				button("Передать посылку",func(): game.finish_job(); show_page(""))
			caption("Баланс   %d ₦"%game.money,16,MINT)
			button("Отойти",func(): show_page(""))
		"ending":
			caption("ГОРОД НА СВЯЗИ",34,ORANGE)
			caption("В приёмниках снова слышны живые голоса. Утренний паром ответил первым. Мара молча пододвинула тебе второй микрофон.")
			caption("История «Частота прилива» завершена. Курьерские заказы доступны в депо, на пароме и в «Маяке».",18,MINT)
			button("Вернуться в город",func(): show_page(""))
	if rows.get_child_count()>0 and not touch:
		for c in rows.get_children():
			if c is Button:
				c.grab_focus()
				break
	queue_redraw()

func toast(s: String,seconds:=5.5) -> void:
	note=s
	note_time=seconds
	queue_redraw()

func _process(delta: float) -> void:
	if page.is_empty(): note_time=maxf(0,note_time-delta)
	redraw_clock-=delta
	if redraw_clock<=0:
		redraw_clock=.08
		queue_redraw()

func lettering(p: Vector2,s: String,px:=16,col:=INK,w:=-1.0) -> void:
	draw_string(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,w,px,col)

func plate(rect: Rect2) -> void:
	draw_rect(rect,Color(.036,.095,.115,.89))
	draw_line(rect.position,rect.position+Vector2(0,rect.size.y),MINT,3)

func map_draw(rect: Rect2, large: bool) -> void:
	draw_rect(rect,Color("17353c"))
	var p: Vector3=game.outdoor_position()
	var at:=Vector2(p.x,p.z)
	var span:=Atlas.BLOCK*Atlas.EDGE*2.2 if large else 185.0
	var center:=Vector2.ZERO if large else at
	var scale_map:=rect.size.x/span
	var origin:=rect.get_center()-center*scale_map
	for i in range(-Atlas.EDGE,Atlas.EDGE+1):
		var sx:=origin.x+i*Atlas.BLOCK*scale_map
		var sy:=origin.y+i*Atlas.BLOCK*scale_map
		if sx>=rect.position.x and sx<=rect.end.x: draw_line(Vector2(sx,rect.position.y),Vector2(sx,rect.end.y),Color("456168"),3)
		if sy>=rect.position.y and sy<=rect.end.y: draw_line(Vector2(rect.position.x,sy),Vector2(rect.end.x,sy),Color("456168"),3)
	var target: String=game.target_id()
	if target!="":
		var door:=Atlas.door(target)
		var path:=Atlas.route(at,Vector2(door.x,door.z))
		for i in range(1,path.size()):
			var a: Vector2=origin+path[i-1]*scale_map
			var b: Vector2=origin+path[i]*scale_map
			# All intermediate road segments are axis aligned. Clip to the viewport.
			if rect.intersects(Rect2(a,Vector2(.1,.1)).expand(b).grow(.1)):
				draw_line(a.clamp(rect.position,rect.end),b.clamp(rect.position,rect.end),MINT,3)
	for id in Atlas.PLACES:
		var q:=Atlas.door(id)
		var point:=origin+Vector2(q.x,q.z)*scale_map
		if rect.grow(-4).has_point(point):
			draw_circle(point,5 if id==target else 3,ORANGE if id==target else INK)
			if large: lettering(point+Vector2(5,-5),Atlas.PLACES[id][1],12)
	var pos:=origin+at*scale_map
	draw_circle(pos,5,Color.WHITE)
	var yaw: float=game.view_yaw
	draw_line(pos,pos+Vector2(-sin(yaw),-cos(yaw))*12,ORANGE,3)
	lettering(rect.position+Vector2(7,17),"N ↑",13,MINT)

func _draw() -> void:
	if not game or not face: return
	if game.death_timer>0.0:
		draw_death()
		return
	if not page.is_empty():
		draw_rect(Rect2(Vector2.ZERO,size),Color(.025,.076,.086,.30))
		if page=="map":
			var side:=minf(size.x*.44,size.y*.78)
			map_box=Rect2(size.x*.53,(size.y-side)*.5,side,side)
			map_draw(map_box,true)
		elif page=="main":
			lettering(Vector2(size.x*.57,size.y*.82),"N E X U S   /   П О Р Т",18,INK)
		if page=="counter" and note_time>0:
			plate(Rect2(Vector2(size.x*.53,size.y*.70),Vector2(size.x*.41,72)))
			draw_multiline_string(face,Vector2(size.x*.55,size.y*.70+24),note,HORIZONTAL_ALIGNMENT_LEFT,size.x*.37,17)
		return
	var p: Vector3=game.outdoor_position()
	plate(Rect2(20,18,385,88))
	lettering(Vector2(33,43),game.story.title().to_upper(),18,ORANGE)
	draw_multiline_string(face,Vector2(33,65),game.task_text(),HORIZONTAL_ALIGNMENT_LEFT,357,16,3,INK)
	var right:=size.x-235
	plate(Rect2(right,18,215,72))
	lettering(Vector2(right+12,43),"%02d:%02d   •   %d ₦"%[int(game.world.hour),int(fmod(game.world.hour,1)*60),game.money],20)
	lettering(Vector2(right+12,68),"HP %d"%ceili(game.health),17,ORANGE)
	draw_wanted(Vector2(size.x-35,112))
	var map_size:=128.0 if touch else 155.0
	var map_pos:=Vector2(21,115) if touch else Vector2(21,size.y-map_size-36)
	map_draw(Rect2(map_pos,Vector2.ONE*map_size),false)
	lettering(map_pos+Vector2(0,map_size+19),Atlas.district(p),15)
	if note_time>0:
		var w:=minf(size.x*.51,610)
		plate(Rect2((size.x-w)/2,size.y-90,w,65))
		draw_multiline_string(face,Vector2((size.x-w)/2+14,size.y-66),note,HORIZONTAL_ALIGNMENT_LEFT,w-28,16,3,INK)
	var hint: String=game.prompt()
	if hint!="":
		var ww:=minf(500,face.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+36)
		plate(Rect2((size.x-ww)/2,size.y*.715,ww,36))
		lettering(Vector2((size.x-ww)/2+14,size.y*.715+24),hint,17)
	if game.vehicle:
		lettering(Vector2(size.x-250,146),"%d км/ч • %s • %d%%"%[roundi(absf(game.vehicle.speed)*3.6),"R" if game.vehicle.gear<0 else str(game.vehicle.gear),roundi(game.vehicle.hp)],18)
	draw_circle(size*.5,2,Color(.85,1,.9,.8))
	if game.flash_left>0:
		var strength: float=game.flash_left/.16
		draw_arc(size*.5,10+(1-strength)*86,0,TAU,48,Color(.45,1,.90,strength),3)
		draw_arc(size*.5,7+(1-strength)*55,0,TAU,48,Color(1,.77,.46,strength),2)
	if touch:
		draw_circle(pad_center,70*scale_ui,Color(.06,.16,.18,.62))
		draw_arc(pad_center,69*scale_ui,0,TAU,40,MINT,2)
		draw_circle(pad_center+stick*48*scale_ui,23*scale_ui,Color(.65,.92,.86,.78))
		for control in touch_actions():
			var pt: Vector2=control[0]
			draw_action(pt,control[1] if control[2]!="pause" else "Пауза",control[2])

const ACTION_ART = preload("res://assets/actions.svg")
const GLYPHS := ["use","car","exit","pulse","fight","view","pause","map","jump","gas","brake","reverse","boost","up","down"]

func draw_action(pt: Vector2, caption: String, action: String) -> void:
	var icon := action
	if action=="car" and (game.vehicle or game.train_driving or is_instance_valid(game.flying)): icon="exit"
	if action=="brake" and not game.vehicle and not game.train_driving: icon="jump"
	if action in ["flight_up","rail_up"]: icon="up"
	if action in ["flight_down","rail_down"]: icon="down"
	if action=="rail_reverse": icon="reverse"
	var scale_factor := scale_ui
	var primary := icon in ["use","gas","up"]
	var tint := Color("ffc780") if primary else MINT
	draw_circle(pt,32*scale_factor,Color(.035,.095,.105,.88))
	draw_arc(pt,31*scale_factor,0,TAU,40,tint,(2.6 if primary else 1.2)*scale_factor,true)
	var glyph_width := ACTION_ART.get_width()/float(GLYPHS.size())
	var origin := pt-Vector2(14,19)*scale_factor
	draw_texture_rect_region(ACTION_ART,Rect2(origin,Vector2.ONE*28*scale_factor),Rect2(glyph_width*GLYPHS.find(icon),0,glyph_width,ACTION_ART.get_height()))
	draw_string(face,pt+Vector2(-33,20)*scale_factor,caption,HORIZONTAL_ALIGNMENT_CENTER,66*scale_factor,roundi(10*scale_factor),tint)

func touch_actions() -> Array:
	if is_instance_valid(game.flying):
		return [[size-Vector2(48,48)*scale_ui,"Вверх","flight_up"],[size-Vector2(124,48)*scale_ui,"Вниз","flight_down"],[size-Vector2(48,124)*scale_ui,"Выход","car"],[Vector2(size.x-48*scale_ui,184*scale_ui),"☰","pause"]]
	if game.train_driving:
		return [[size-Vector2(48,48)*scale_ui,"Тяга +","rail_up"],[size-Vector2(124,48)*scale_ui,"Тяга −","rail_down"],[size-Vector2(48,124)*scale_ui,"Тормоз","brake"],[size-Vector2(124,124)*scale_ui,"Реверс","rail_reverse"],[size-Vector2(200,48)*scale_ui,"Выход","car"],[Vector2(size.x-48*scale_ui,184*scale_ui),"☰","pause"]]
	if game.vehicle:
		return [[size-Vector2(48,48)*scale_ui,"Газ","gas"],[size-Vector2(124,48)*scale_ui,"Назад","reverse"],[size-Vector2(48,124)*scale_ui,"Тормоз","brake"],[size-Vector2(124,124)*scale_ui,"Выход","car"],[size-Vector2(200,48)*scale_ui,"Вид","view"],[size-Vector2(200,124)*scale_ui,"Турбо","boost"],[Vector2(size.x-48*scale_ui,184*scale_ui),"☰","pause"],[Vector2(size.x-124*scale_ui,184*scale_ui),"GPS","map"]]
	return [[size-Vector2(48,48)*scale_ui,"Действ.","use"],[size-Vector2(124,48)*scale_ui,"Авто","car"],[size-Vector2(48,124)*scale_ui,"Импульс","pulse"],[size-Vector2(124,124)*scale_ui,"Удар","fight"],[size-Vector2(200,124)*scale_ui,"Вид","view"],[Vector2(size.x-48*scale_ui,184*scale_ui),"☰","pause"],[Vector2(size.x-124*scale_ui,184*scale_ui),"GPS","map"],[size-Vector2(200,48)*scale_ui,"Прыжок" if not game.vehicle else "Тормоз","brake"]]

var pedal_id := -1
var pedal := 0.0

func handle_touch(event: InputEvent) -> bool:
	if not page.is_empty() or not touch: return false
	if event is InputEventScreenTouch:
		if event.pressed:
			if stick_id==-1 and event.position.distance_to(pad_center)<100*scale_ui:
				stick_id=event.index
				stick=((event.position-pad_center)/(54*scale_ui)).limit_length(1)
			else:
				for c in touch_actions():
					if event.position.distance_to(c[0])<34*scale_ui:
						if c[2] in ["gas","reverse"]:
							if pedal_id==-1:
								pedal_id=event.index
								pedal=1.0 if c[2]=="gas" else -1.0
						else: game.command(c[2])
						return true
				if look_id==-1: look_id=event.index
		else:
			if event.index==pedal_id:
				pedal_id=-1
				pedal=0.0
			if event.index==stick_id:
				stick_id=-1
				stick=Vector2.ZERO
			if event.index==look_id: look_id=-1
		return true
	if event is InputEventScreenDrag:
		if event.index==stick_id: stick=((event.position-pad_center)/(54*scale_ui)).limit_length(1)
		elif event.index==look_id: game.look(event.relative*.78)
		return true
	return false

func draw_wanted(anchor: Vector2) -> void:
	var count: int=game.stars()
	for i in 5:
		var center := anchor-Vector2((4-i)*32,0)
		var points := PackedVector2Array()
		for j in 10:
			var angle := -PI*.5+j*PI/5.0
			var radius := 13.0 if j%2==0 else 5.7
			points.append(center+Vector2(cos(angle),sin(angle))*radius)
		draw_colored_polygon(points,Color("f4f4f4") if i<count else Color(.15,.17,.19,.7))
		points.append(points[0])
		draw_polyline(points,Color(.02,.02,.02,.95),1.8,true)

func draw_death() -> void:
	var elapsed: float=3.5-game.death_timer
	var fade := clampf(elapsed/.65,0.0,1.0)
	draw_rect(Rect2(Vector2.ZERO,size),Color(.05,.05,.05,.58*fade))
	var band := size.y*.20
	draw_rect(Rect2(0,(size.y-band)*.5,size.x,band),Color(0,0,0,.83*fade))
	var font_size := roundi(clampf(size.x*.085,42,110))
	var word := "WASTED"
	var baseline := size.y*.5+font_size*.33
	draw_string_outline(face,Vector2(0,baseline),word,HORIZONTAL_ALIGNMENT_CENTER,size.x,font_size,5,Color(0,0,0,fade))
	draw_string(face,Vector2(0,baseline),word,HORIZONTAL_ALIGNMENT_CENTER,size.x,font_size,Color(.76,.09,.12,fade))
