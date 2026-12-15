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
	if "--smoke" in OS.get_cmdline_user_args():
		assert(get_child_count() > 36)
		print("ASTRALIS_OK")
		get_tree().quit()
