extends Node3D
var rig = XROrigin3D.new()
var eye = XRCamera3D.new()
var left = XRController3D.new()
var right = XRController3D.new()
var vr = false
var rng = RandomNumberGenerator.new()
var sun = DirectionalLight3D.new()
var sky = Environment.new()
var mats = {}

func shape(parent, pos, size3, tint, sides=0, taper=1.0, glow=false):
	var obj = MeshInstance3D.new()
	if sides:
		var mesh = CylinderMesh.new()
		mesh.radial_segments = sides
		mesh.rings = 0
		mesh.top_radius = 0.5*taper
		mesh.bottom_radius = 0.5
		mesh.height = 1
		obj.mesh = mesh
	else:
		obj.mesh = BoxMesh.new()
	obj.scale = size3
	obj.position = pos
	var key = tint+str(glow)
	if not mats.has(key):
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(tint)
		if glow:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mats[key] = mat
	obj.material_override = mats[key]
	parent.add_child(obj)
	return obj

func _ready():
	var xr = XRServer.find_interface("OpenXR")
	vr = xr != null and xr.is_initialized()
	add_child(rig)
	rig.add_child(eye)
	for hand in [left,right]:
		hand.tracker = "left_hand" if hand == left else "right_hand"
		hand.pose = "aim"
		rig.add_child(hand)
	if vr:
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	else:
		eye.position.y = 1.65
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	add_child(sun)
	sun.rotation_degrees = Vector3(-48,30,0)
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("80cbd8")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("c6daff")
	sky.ambient_light_energy = 0.55
	eye.environment = sky
	shape(self,Vector3(0,-0.1,0),Vector3(110,0.2,110),"497963")
	for i in 36:
		var p = Vector3(54,0,0).rotated(Vector3.UP,i*TAU/36)
		shape(self,p,Vector3(22, rng.randf_range(15,42),22),"436079",6,0)
	start()

const ROLES = ["Воин","Плут","Чародей","Следопыт"]
# name, damage, reach, recovery, cost, colour
const GEAR = [
	["Короткий меч",12,2.4,0.52,0,"c6eeff"],
	["Кинжал",8,1.9,0.28,7,"f7d8aa"],
	["Посох искр",10,8.0,0.65,14,"80ffdc"],
	["Лук",16,11.0,0.87,18,"eea268"],
	["Боевой молот",30,2.2,1.05,22,"d2bda6"],
	["Рапира",17,2.7,0.48,28,"fff2da"],
	["Копьё",23,3.7,0.72,34,"a4f6e1"],
	["Секира",40,2.7,1.1,42,"ff8d71"],
	["Арбалет",39,13.0,1.3,50,"ffdc83"],
	["Жезл рассвета",24,10.0,0.56,68,"8aefff"]]
const HOME = Vector3(0,0,3)
const GATE = Vector3(0,0,-29)
const CELLAR = Vector3(150,0,0)
var seed_id = 0
var role = 0
var gold = 8
var xp = 0
var hp = 120.0
var herbs = 0
var ore = 0
var weapon = 0
var owned = [0]
var offer = 1
var quest = {}
var actors = []
var walls = []
var clock = 0.26
var time = 0.0
var cooldown = 0.0
var turn_lock = false
var nearby
var hud
var notice = ""
var until = 0.0
var blade
var did = {}
var in_depth = false
var level_root
var outside
var inside
var spawned = 0
var victory = false
var moon
var dial
var skill_ready = 0.0

func group(parent,p):
	var node = Node3D.new()
	parent.add_child(node)
	node.position = p
	return node

func label(parent,p,words,scale_px=0.004):
	var l = Label3D.new()
	parent.add_child(l)
	l.position = p
	l.text = words
	l.font_size = 34
	l.pixel_size = scale_px
	l.outline_size = 8
	l.modulate = Color("fff3cd")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.visibility_range_end = 12
	return l

func block(p,s,c):
	shape(level_root,p,s,c)
	walls.append(Rect2(p.x-s.x/2.0,p.z-s.z/2.0,s.x,s.z).grow(0.32))

func actor(kind,p,title,shade="f4cb83"):
	var n = group(level_root,p)
	var a = {"node":n,"kind":kind,"title":title,"home":p,"life":40,"max":40,"wake":0.0,"hit":0.0,"wind":false,"id":spawned}
	spawned += 1
	actors.append(a)
	var h = 1.4
	match kind:
		"inn","shop","class":
			shape(n,Vector3.UP*0.52,Vector3(0.83,1.05,0.83),shade,7,0.56)
			shape(n,Vector3.UP*1.29,Vector3.ONE*0.54,"b87658",8)
			shape(n,Vector3.UP*1.65,Vector3(0.88,0.45,0.88),shade,7,0.1)
			for side in [-1,1]:
				shape(n,Vector3(side*0.12,1.34,0.248),Vector3(0.06,0.09,0.06),"162437")
			h = 2.12
		"ore","herb":
			for i in 3:
				var stem = shape(n,Vector3((i-1)*0.16,0.28,0),Vector3(0.24,0.65-i*0.08,0.24),shade,5,0.0,true)
				stem.rotation.z = (1-i)*0.4
			h = 0.92
		"gate","exit":
			for side in [-1,1]:
				block(p+Vector3(side*1.7,1.6,0),Vector3(0.65,3.2,0.8),"38475c")
			shape(n,Vector3.UP*3.3,Vector3(4.2,0.5,1.1),"56687c")
			shape(n,Vector3.UP*1.45,Vector3(2.7,2.9,0.1),"366783")
			h = 2.25
		"chest":
			shape(n,Vector3.UP*0.4,Vector3(1.2,0.8,0.7),"995136")
			shape(n,Vector3.UP*0.53,Vector3(1.23,0.12,0.74),"ffca65")
		"foe":
			var tier = ["Блуждающий огонь","Камнегрыз","Страж затмения"].find(title)
			a.max = [26,54,110][tier]
			a.life = a.max
			a.power = [6,10,16][tier]
			shape(n,Vector3.UP*0.83,Vector3(1.2,1.4,1.2),shade,6,0.4)
			for s in [-1,1]:
				shape(n,Vector3(s*0.29,1.52,0),Vector3(0.23,0.72,0.23),"ffb579",5,0)
			shape(n,Vector3.UP*1.02,Vector3(0.98,0.11,0.98),"ff604a",8,1,true)
			h = 2.1
	a.tag = label(n,Vector3.UP*h,title)
	return a

func village(p,town,owner):
	for i in [-1,0,1]:
		var base = p+Vector3(i*7,0,-6 if i == 0 else -3)
		block(base+Vector3.UP*1.5,Vector3(5,3,4),"e0ad78")
		shape(outside,base+Vector3.UP*4,Vector3(8,2.5,8),"963e3f" if i == 0 else "296065",4,0.12).rotation.y = PI/4
		shape(outside,base+Vector3(0,1,2.01),Vector3(1.22,2,0.1),"533536")
		for side in [-1,1]:
			shape(outside,base+Vector3(side*1.6,1.6,2.04),Vector3(0.74,0.95,0.1),"ffd586",0,1,true)
	label(outside,p+Vector3(0,3,-3.84),town+"   ✦   ТАВЕРНА",0.007)
	actor("inn",p+Vector3(0,0,-2),owner+" · заказы","8c4660")
	actor("shop",p+Vector3(6,0,0),"Тея · торговля","238d85")
	actor("class",p+Vector3(-6,0,0),"Рун · класс","494678")

func generate():
	outside = group(self,Vector3.ZERO)
	inside = group(self,Vector3.ZERO)
	level_root = outside
	village(Vector3.ZERO,"ТИХАЯ ПРИСТАНЬ","Ива")
	village(Vector3(29,0,16),"МЕДОВЫЙ БРОД","Эль")
	actor("gate",GATE,"Колодец звёзд")
	shape(outside,Vector3(4,0.015,-13),Vector3(2.8,0.03,34),"b59869")
	shape(outside,Vector3(16,0.012,3),Vector3(28,0.02,2.8),"b59869")
	shape(outside,Vector3(29,0.011,9),Vector3(2.8,0.02,14),"b59869")
	for i in 115:
		var p = Vector3(rng.randf_range(-43,43),0,rng.randf_range(-43,43))
		if p.length()<10 or p.distance_to(Vector3(29,0,16))<11 or abs(p.x-4)<2 or abs(p.z-3)<2 or p.distance_to(GATE)<4 or abs(p.x-29)<2:
			continue
		var h = rng.randf_range(2.6,6)
		block(p+Vector3.UP*0.7,Vector3(0.46,1.4,0.46),"563e37")
		shape(outside,p+Vector3.UP*(1+h/2),Vector3(h*0.65,h,h*0.65),["246051","214f54","41745b"][rng.randi_range(0,2)],6,0)
	for i in 36:
		var p = Vector3(rng.randf_range(-18,18),0,rng.randf_range(7,24) if i%2 else rng.randf_range(-26,-11))
		if clear_at(p):
			actor("herb" if i%2 else "ore",p,"Лунолист" if i%2 else "Эфирит","94ff9c" if i%2 else "6ceaff")
	for i in 14:
		var p = Vector3(rng.randf_range(-20,20),0,rng.randf_range(-26,-12))
		if clear_at(p):
			actor("foe",p,"Камнегрыз" if i%3==0 else "Блуждающий огонь","622f56")
	level_root = inside
	# Randomized depth-first spanning tree over nine vault rooms.
	var stack = [Vector2i.ZERO]
	var visited = stack.duplicate()
	var doors = []
	var far = Vector2i.ZERO
	var distance = 0
	while stack.size():
		var at = stack.back()
		var options = []
		for step in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.UP]:
			var dest = at+step
			if Rect2i(0,0,3,3).has_point(dest) and not visited.has(dest):
				options.append(dest)
		if options.is_empty():
			stack.pop_back()
		else:
			var next = options[rng.randi_range(0,options.size()-1)]
			doors.append(at+next)
			stack.append(next)
			visited.append(next)
			if stack.size()>distance:
				distance = stack.size()
				far = next
	for cell in visited:
		var p = CELLAR+Vector3(cell.x*8,0,-cell.y*8)
		shape(inside,p-Vector3.UP*0.1,Vector3(8,0.2,8),"394059")
		shape(inside,p+Vector3.UP*4.1,Vector3(8,0.2,8),"222035")
		shape(inside,p+Vector3.UP*3.95,Vector3(1,0.06,1),"96efdf",6,1,true)
		for dir in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.UP,Vector2i.LEFT]:
			if (dir.x<0 and cell.x>0) or (dir.y<0 and cell.y>0):
				continue
			var center = p+Vector3(dir.x*4,2,-dir.y*4)
			var axis = Vector3(abs(dir.y),0,abs(dir.x))
			if doors.has(cell*2+dir):
				for s in [-1,1]:
					block(center+axis*s*2.7,Vector3(0.24,4,0.24)+axis*2.36,"514968")
			else:
				block(center,Vector3(0.24,4,0.24)+axis*7.76,"45405a")
		if cell == Vector2i.ZERO:
			actor("exit",p+Vector3(0,0,3),"К поверхности")
		else:
			actor("foe",p,"Страж затмения" if cell == far else "Камнегрыз","794486")
			if cell == far or rng.randf()<0.45:
				actor("chest",p+Vector3(2,0,-2),"Сундук")
	inside.hide()
	level_root = outside
	assert(visited.size()==9 and doors.size()==8)

func clear_at(p):
	if p.x<90 and (abs(p.x)>47 or abs(p.z)>47):
		return false
	for rect in walls:
		if rect.has_point(Vector2(p.x,p.z)):
			return false
	return true

func open_line(a,b):
	for rect in walls:
		if Geometry2D.segment_intersects_segment(Vector2(a.x,a.z),Vector2(b.x,b.z),rect.position,rect.end) != null:
			return false
		if Geometry2D.segment_intersects_segment(Vector2(a.x,a.z),Vector2(b.x,b.z),Vector2(rect.end.x,rect.position.y),Vector2(rect.position.x,rect.end.y)) != null:
			return false
	return true

func say(s):
	notice = s
	until = time+5

func max_hp():
	return [120,90,82,100][role]+10*int(xp/100.0)

func task_text():
	if quest.is_empty():
		return "Заказ в таверне • эфирит к северу, травы к югу"
	return "%s   %d/%d   •   %s" % [quest.goal,quest.count,quest.need,quest.owner]

func progress(what):
	if quest.get("kind","")==what:
		quest.count = min(quest.count+1,quest.need)
		if quest.count == quest.need:
			say("Задание выполнено. Вернись к "+quest.owner)

func interact(alt=false):
	if nearby == null:
		if alt:
			weapon = owned[(owned.find(weapon)+1)%owned.size()]
			equip()
		elif herbs>0 and hp<max_hp():
			herbs -= 1
			hp = min(max_hp(),hp+35)
			say("Лунолист • +35 здоровья")
		return
	var a = nearby
	match a.kind:
		"inn":
			if quest.is_empty():
				var i = rng.randi_range(0,3)
				var amount = 1 if i==3 else rng.randi_range(2,4)
				quest = {"owner":a.title,"goal":["Собери лунолист","Добудь эфирит","Победи врагов","Открой сундук"][i],"kind":["herb","ore","foe","chest"][i],"need":amount,"count":0,"pay":12+amount*3+i*5}
				say("Заказ принят • награда %d монет"%quest.pay)
			elif quest.owner==a.title and quest.count>=quest.need:
				gold += quest.pay
				xp += 65
				say("Получено %d монет и 65 опыта"%quest.pay)
				quest = {}
				hp = max_hp()
			else:
				say(task_text())
		"shop":
			if alt:
				offer = (offer+1)%GEAR.size()
			elif offer==0:
				gold += ore*4+herbs*2
				ore = 0
				herbs = 0
				say("Ресурсы проданы")
			elif owned.has(offer) or gold>=GEAR[offer][4]:
				if not owned.has(offer):
					gold -= GEAR[offer][4]
					owned.append(offer)
				weapon = offer
				equip()
			else:
				say("Не хватает монет")
		"class":
			role = (role+1)%4
			hp = min(hp,max_hp())
			if not owned.has(role):
				owned.append(role)
			weapon = role
			equip()
		"ore","herb","chest":
			if a.kind=="chest":
				var roll = rng.randi_range(1,20)+(6 if role==1 else 2)
				if roll<12:
					say("Замок • %d против 12. Попробуй ещё раз."%roll)
					return
				gold += 14
				say("Замок открыт • +14 монет")
			elif a.kind=="ore":
				ore += 1
			else:
				herbs += 1
			progress(a.kind)
			a.wake = time+60
			a.node.hide()
		"gate","exit":
			teleport(a.kind=="gate")
	nearby = null
	save_game()

func teleport(deep):
	in_depth = deep
	outside.visible = not deep
	inside.visible = deep
	rig.position = CELLAR if deep else GATE+Vector3.BACK*3
	nearby = null

func equip():
	if blade:
		blade.free()
	blade = group(right if vr else eye,Vector3.ZERO if vr else Vector3(0.27,-0.23,-0.4))
	var c = GEAR[weapon][5]
	var length_z = [0.82,0.42,1.1,0.55,0.68,0.92,1.45,0.83,0.64,0.72][weapon]
	shape(blade,Vector3(0,0,-0.5*length_z),Vector3(0.048,0.048,length_z),c)
	shape(blade,Vector3.ZERO,Vector3(0.24,0.044,0.06),"c89248")
	if weapon in [2,9]:
		shape(blade,Vector3.FORWARD*length_z,Vector3.ONE*0.17,c,6,0,true)
	elif weapon in [3,8]:
		shape(blade,Vector3.FORWARD*0.38,Vector3(0.75,0.04,0.07),c).rotation.z = 1.3 if weapon==3 else 0
	elif weapon in [4,7]:
		shape(blade,Vector3.FORWARD*length_z,Vector3(0.38,0.14,0.19),c)
	say(ROLES[role]+" • "+GEAR[weapon][0])

func attack():
	var w = GEAR[weapon]
	cooldown = w[3]*(0.8 if role==1 else 1.0)
	var src = right if vr else eye
	var target = null
	var best = 0.72 if w[2]<4 else 0.96
	for a in actors:
		if a.kind!="foe" or a.wake>0 or not a.node.is_visible_in_tree():
			continue
		var delta_pos = a.node.position+Vector3.UP*clamp(src.global_position.y,0.65,1.42)-src.global_position
		var dot = -src.global_basis.z.dot(delta_pos.normalized())
		if delta_pos.length()<w[2] and dot>best and open_line(src.global_position,a.node.position):
			target = a
			best = dot
	if target==null:
		return
	var bonus = (role==0 and w[2]<4) or (role==2 and weapon in [2,9]) or (role==3 and weapon in [3,8])
	target.life -= int((2 if time<marked else 1)*w[1]*(1.35 if bonus else 1.0))+int(xp/100.0)*2
	target.node.scale = Vector3(1.15,0.78,1.15)
	if target.life<=0:
		target.node.hide()
		target.wake = time+45
		if target.max==110 and not victory:
			victory = true
			gold += 60
			xp += 100
			say("Затмение снято! +60 монет • +100 опыта")
		gold += 3
		xp += 15
		progress("foe")
		save_game()

func update_actors(dt):
	nearby = null
	var best = 2.85
	var player = eye.global_position*Vector3(1,0,1)
	for a in actors:
		var n = a.node
		if a.wake>0:
			if a.wake>time:
				continue
			a.wake = 0
			n.position = a.home
			a.life = a.max
			a.wind = false
			n.show()
		if not n.is_visible_in_tree():
			continue
		var gap = player-n.position
		var d = gap.length()
		if a.kind!="foe":
			if d<best and open_line(player,n.position):
				best = d
				nearby = a
			continue
		if time<vanish:
			a.wind = false
			continue
		if d>10:
			continue
		n.scale = n.scale.lerp(Vector3.ONE,min(1.0,dt*6))
		if not open_line(player,n.position):
			a.wind = false
			continue
		a.tag.text = ("⚠ " if a.wind else "")+a.title+"  "+str(a.life)
		a.tag.modulate = Color("ff715b") if a.wind else Color("fff3cd")
		if a.wind:
			if time>=a.hit:
				if d<2.1:
					hp -= a.power*(1.3 if clock>0.72 else 1.0)
					say("Удар • "+a.title)
				a.wind = false
				a.hit = time+1
		elif d<1.6 and time>a.hit:
			a.wind = true
			a.hit = time+0.65
		elif d>1.4:
			var dest = n.position+gap.normalized()*dt*1.35
			if clear_at(dest):
				n.position = dest
	if hp<=0:
		teleport(false)
		rig.position = HOME
		gold = int(gold*0.85)
		hp = max_hp()
		say("Ты в Пристани. Потеряно 15% монет.")
		save_game()

func save_game():
	if testing:
		return
	var f = FileAccess.open("user://journey.save",FileAccess.WRITE)
	if f:
		f.store_var([seed_id,role,gold,xp,herbs,ore,weapon,owned,quest,clock,hp,victory])

var testing = false
func start():
	testing = "--smoke" in OS.get_cmdline_user_args()
	seed_id = 721 if testing else randi()
	if not testing and FileAccess.file_exists("user://journey.save"):
		var data = FileAccess.open("user://journey.save",FileAccess.READ).get_var()
		if data is Array and data.size()>=11:
			seed_id = data[0]
			role = data[1]
			gold = data[2]
			xp = data[3]
			herbs = data[4]
			ore = data[5]
			weapon = data[6]
			owned = data[7]
			quest = data[8]
			clock = data[9]
			hp = data[10]
			victory = data.size()>11 and data[11]
	rng.seed = seed_id
	rig.position = HOME
	generate()
	setup_voice()
	landmarks()
	hud = label(eye,Vector3(0,-0.34,-1.45),"",0.00072)
	hud.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	hud.no_depth_test = true
	hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.width = 1780
	equip()
	if testing:
		smoke()
	else:
		say("ASTRALIS • Найди Иву, затем победи Стража в северном склепе")

func smoke():
	assert(clear_at(HOME))
	nearby = actors[0]
	interact()
	assert(not quest.is_empty())
	for i in quest.need:
		progress(quest.kind)
	nearby = actors[0]
	interact()
	assert(quest.is_empty() and gold>8)
	teleport(true)
	assert(clear_at(CELLAR))
	teleport(false)
	update_actors(0.016)
	nearby = actors[2]
	interact()
	assert(role==1 and weapon==1)
	nearby = actors[1]
	offer = 2
	interact()
	assert(weapon==2)
	var foe = actor("foe",HOME+Vector3.FORWARD*2,"Блуждающий огонь")
	assert(foe.node.is_visible_in_tree())
	rig.position = HOME
	eye.look_at(foe.node.global_position+Vector3.UP*1.35)
	attack()
	assert(foe.life<foe.max)
	foe.node.hide()
	assert(not open_line(HOME,Vector3(0,0,-10)))
	print("ASTRALIS_OK ",actors.size()," actors")
	get_tree().quit()

func _input(e):
	if vr:
		return
	if e is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		rig.rotate_y(-e.relative.x*0.003)
		eye.rotation.x = clamp(eye.rotation.x-e.relative.y*0.003,-1.3,1.3)
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func pressed(key,state):
	var was = did.get(key,false)
	did[key] = state
	return state and not was

func _physics_process(dt):
	time += dt
	clock = fmod(clock+dt/480,1.0)
	var daylight = clamp(sin(clock*TAU)*0.8+0.45,0.0,1.0)
	sun.light_energy = daylight
	sun.rotation.x = -clock*TAU
	sky.background_color = Color("101933").lerp(Color("8ed9e4"),daylight)
	sky.ambient_light_energy = 0.36 if in_depth else 0.26+daylight*0.42
	var move = left.get_vector2("primary") if vr else Vector2(float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),float(Input.is_key_pressed(KEY_W))-float(Input.is_key_pressed(KEY_S)))
	var turn = right.get_vector2("primary").x if vr else 0.0
	if abs(turn)>0.7 and not turn_lock:
		var before = eye.global_position
		rig.rotate_y(-sign(turn)*PI/6)
		rig.position += before-eye.global_position
		turn_lock = true
	if abs(turn)<0.3:
		turn_lock = false
	var forward = (-eye.global_basis.z*Vector3(1,0,1)).normalized()
	if move.length()>0.18:
		var velocity = (forward*move.y+forward.cross(Vector3.UP)*move.x).limit_length()*dt*3.1
		for offset in [Vector3.RIGHT*velocity.x,Vector3.BACK*velocity.z]:
			if clear_at(eye.global_position+offset):
				rig.position += offset
	update_actors(dt)
	voice_tick()
	adventure_tick()
	if pressed("use",right.is_button_pressed("ax_button") if vr else Input.is_key_pressed(KEY_E)):
		interact()
	if pressed("alt",right.is_button_pressed("by_button") if vr else Input.is_key_pressed(KEY_Q)):
		interact(true)
	cooldown -= dt
	if cooldown<=0 and (right.get_float("trigger")>0.55 if vr else Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		attack()
	blade.rotation.x = -sin(PI*clamp(cooldown/GEAR[weapon][3],0.0,1.0))*0.74
	var hint = "A/E • лечение   B/Q • сменить предмет"
	if nearby:
		hint = "A/E • "+nearby.title
		if nearby.kind in ["inn","class","shop"]:
			hint += "   X/V • говорить"
		if nearby.kind=="shop":
			hint = "B/Q ▸   A/E • "+("продать всё сырьё" if offer==0 else GEAR[offer][0]+"  "+str(GEAR[offer][4])+" мон.")
	hud.text = "%s %d  ·  HP %d/%d  ·  %d мон.  ·  травы %d  ·  руда %d\n%s\n%s"%[ROLES[role],1+int(xp/100.0),hp,max_hp(),gold,herbs,ore,task_text(),hint]
	var cardinal = ["С","СЗ","З","ЮЗ","Ю","ЮВ","В","СВ"][posmod(roundi(eye.global_basis.get_euler().y*4/PI),8)]
	hud.text += "\n"+cardinal+"  •  "+("Склеп" if in_depth else "Врата %d м"%rig.position.distance_to(GATE))+"   •   "+("Y/R "+TALENTS[role] if skill_ready<=time else "Откат %d с"%ceil(skill_ready-time))
	if until>time:
		hud.text += "\n"+notice

var mic = AudioStreamPlayer.new()
var recorder = AudioEffectRecord.new()
var http = HTTPRequest.new()
var speaker = null
var recording = false
var started = 0.0
var waiting = false
var held = false

func setup_voice():
	add_child(http)
	http.timeout = 90
	http.request_completed.connect(answer)
	AudioServer.add_bus()
	var bus = AudioServer.bus_count-1
	AudioServer.set_bus_name(bus,"Voice")
	AudioServer.set_bus_mute(bus,true)
	recorder.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(bus,recorder)
	add_child(mic)
	mic.bus = "Voice"
	mic.stream = AudioStreamMicrophone.new()

func voice_tick():
	var down = left.is_button_pressed("ax_button") if vr else Input.is_key_pressed(KEY_V)
	if down and not held and not waiting and nearby and nearby.kind in ["inn","class","shop"]:
		if OS.get_name()=="Android" and not OS.get_granted_permissions().has("android.permission.RECORD_AUDIO"):
			OS.request_permission("RECORD_AUDIO")
			say("Разреши микрофон и снова зажми X")
		else:
			speaker = nearby
			started = time
			recording = true
			mic.play()
			recorder.set_recording_active(true)
	held = down
	if recording:
		say("● Говори • отпусти X/V для отправки на свой ПК")
		if not down or time-started>12:
			recording = false
			recorder.set_recording_active(false)
			mic.stop()
			var wav = recorder.get_recording()
			if time-started<0.35 or wav==null or wav.data.is_empty():
				say("Не слышно. Удерживай X/V во время разговора.")
				return
			var payload = {"npc":speaker.title,"job":speaker.kind,"quest":task_text(),"role":ROLES[role],"rate":wav.mix_rate,"channels":2 if wav.stereo else 1,"pcm":Marshalls.raw_to_base64(wav.data)}
			waiting = http.request("http://127.0.0.1:8787/talk",["Content-Type: application/json"],HTTPClient.METHOD_POST,JSON.stringify(payload))==OK
			say("Слушаю…" if waiting else "Голосовой сервер недоступен")

func answer(result,code,_headers,body):
	waiting = false
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		say("Нет ответа с ПК • A/E для обычного взаимодействия")
		return
	var reply = JSON.parse_string(body.get_string_from_utf8())
	if not reply is Dictionary or not reply.has("text"):
		return
	if speaker==nearby and speaker.kind=="inn" and reply.get("contract",false) and (quest.is_empty() or (quest.owner==speaker.title and quest.count>=quest.need)):
		interact()
	var words = str(reply.text).left(220)
	say(speaker.title+" • "+words)
	until = time+12
	var voices = DisplayServer.tts_get_voices_for_language("ru")
	if voices.size():
		DisplayServer.tts_speak(words,voices[0],80,1.0,1.0,0,true)

const TALENTS = ["Второе дыхание","Ускользание","Вспышка","Метка"]
var vanish = 0.0
var marked = 0.0

func adventure_tick():
	moon.position = rig.position+Vector3(32,26,-50)
	moon.visible = not in_depth and clock>=0.5
	dial.rotation.y = -rig.rotation.y
	if pressed("power",left.is_button_pressed("by_button") if vr else Input.is_key_pressed(KEY_R)) and skill_ready<=time:
		skill_ready = time+16
		match role:
			0:
				hp = min(max_hp(),hp+40)
			1:
				vanish = time+6
			2:
				for a in actors:
					if a.kind=="foe" and a.wake==0 and a.node.position.distance_to(rig.position)<5 and open_line(rig.position,a.node.position):
						a.life = max(1,a.life-25)
						a.wind = false
						a.hit = time+3
			3:
				marked = time+7
		say(TALENTS[role])

func landmarks():
	moon = shape(self,Vector3.ZERO,Vector3.ONE*7,"fff5cc",24,1,true)
	moon.rotation.x = PI/2
	dial = group(rig,Vector3(0,1.05,0))
	shape(dial,Vector3(0,0,-0.36),Vector3(0.06,0.02,0.13),"6ffff1",4,0,true).rotation.x = -PI/2
	if vr:
		shape(left,Vector3.ZERO,Vector3(0.09,0.09,0.16),"266568",8)
		shape(left,Vector3(0,0.05,0),Vector3(0.064,0.025,0.07),"92ffe6",6,1,true)
	shape(right if vr else eye,Vector3(0,0,-1.2),Vector3.ONE*0.006,"fff3bc",6,1,true)
	for z in range(-27,4,5):
		var p = Vector3(5.58,0,z)
		shape(outside,p+Vector3.UP*0.78,Vector3(0.09,1.56,0.09),"663e2f")
		shape(outside,p+Vector3.UP*1.6,Vector3(0.32,0.52,0.32),"ffb660",6,0.7,true)
	label(outside,Vector3(4,2.1,1),"↑  Склеп     •     Брод  →")
