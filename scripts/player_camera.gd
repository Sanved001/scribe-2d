extends Camera2D
@export var player:CharacterBody2D

@export var smooth_speed:float = 2

@export var lookahead_camera_enabled:bool = true
@export var lookahead_distance_x:float = 100
@export var lookahead_distance_y:float = 300



var max_velocity = Vector2(200, 300)
var target_offset: Vector2 = Vector2.ZERO



var starting_limit_left:int 
var starting_limit_right:int
var starting_limit_top:int
var starting_limit_bottom:int
var ActiveCameraZones:Array[Area2D] = []
var CurrentActiveCameraZone:Area2D
var camera_waypoints: Node2D
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	#SignalBus.Respawn.connect(Respawn)
	SignalBus.Add_Active_CameraZone.connect(Add_Active_CameraZone)
	SignalBus.Remove_Active_CameraZone.connect(Remove_Active_CameraZone)

	if not lookahead_camera_enabled: 
		self.position_smoothing_enabled = false
	
	starting_limit_left = limit_left
	starting_limit_right = limit_right
	starting_limit_top = limit_top
	starting_limit_bottom = limit_bottom
	
	

func _process(delta: float) -> void:
	#queue_redraw()
	
	
	var x_ratio = clampf(player.velocity.x / max_velocity.x, -1.0, 1.0)
	var y_ratio = clampf(player.velocity.y / max_velocity.y, -1.0, 1.0)

	target_offset = Vector2(x_ratio*lookahead_distance_x, y_ratio*lookahead_distance_y)
	# frame rate independent weight for lerp
	var fps_independent_weight = 1.0 - exp(-smooth_speed * delta)

	#offset = offset.lerp(target_offset, fps_independent_weight)
	#offset.y = min(offset.y, lookahead_distance_y)
	if lookahead_camera_enabled:
		position = position.lerp(target_offset, fps_independent_weight)
		position.y = min(position.y, lookahead_distance_y)
	
	
	
	# THEORY
	'''The Camera currently clips through limits because of Camera offset
	and we can't just clamp the camera to the values as it stutturs since the
	offset is trying to push into the wall but the clamp is dragging it back.
	So, the plan is: Having a buffer zone a few hundred pixels away from the 
	Limit and perform some calculations if the player is inside the buffer zone
	and moving towards the edge,
	
	First We take the full Distance Between the Buffer zone Edge and the camera Limit Edge ("Whole Distance"):
		
		
	Second We take the distance between the player and the camera limit Edge ("Part Distance")
		
		<example>
		Part Distance = mod(right_limit - Player.Global_Position.x)
		
	Third We perform the percentage calculation:
		
		slowing_percentage =  ( Part Distance / Whole Distance ) * 100
		(Done Independently for both the axes)
		
	Fourth We multiply the slowing percentage for both the lookahead Distances
	And DONE!
	
	BUT what about when the player is moving back towards the open room?
	'''
	
	var Active_CameraZoneCollider:CollisionShape2D
	for i in ActiveCameraZones[0].get_children():
		if i is CollisionShape2D:
			Active_CameraZoneCollider = i
	
	# Get Camera Waypoints
	camera_waypoints = ActiveCameraZones[0].get_node('CameraWaypoints')

	# ACZC = Active_CameraZoneCollider
	# GET THE TOP, BOTTOM, LEFT, RIGHT of the Active_CameraZoneCollider
	var ACZC_extents = Active_CameraZoneCollider.shape.size / 2
	var ACZC_left:float = Active_CameraZoneCollider.global_position.x - ACZC_extents.x
	var ACZC_right:float = Active_CameraZoneCollider.global_position.x + ACZC_extents.x
	var ACZC_top:float = Active_CameraZoneCollider.global_position.y  - ACZC_extents.y
	var ACZC_bottom:float = Active_CameraZoneCollider.global_position.y + ACZC_extents.y
	
	
	
	# get X change and Y change
	var Y_change_top:float = abs(limit_top - ACZC_top)
	var Y_change_bottom:float = abs(limit_bottom - ACZC_bottom)
	var X_change_left:float = abs(limit_left - ACZC_left)
	var X_change_right:float = abs(limit_right - ACZC_right)
	
	if CurrentActiveCameraZone == null:
		CurrentActiveCameraZone = ActiveCameraZones[0]
		limit_left = ACZC_left
		limit_right = ACZC_right
		limit_top = ACZC_top
		limit_bottom = ACZC_bottom
	
	if CurrentActiveCameraZone != ActiveCameraZones[0]:
		# Active camera zone has changed, tween the limit
		Set_Camera_Limit(ACZC_top, ACZC_bottom, ACZC_left, ACZC_right,\
		Y_change_top, Y_change_bottom, X_change_left, X_change_right)
		CurrentActiveCameraZone = ActiveCameraZones[0]
	
	#if not limit_top == ACZC_top and limit_bottom == ACZC_bottom\
	   #and limit_left == ACZC_left and limit_right == ACZC_right:
		## Tween the limits to match them
		#Set_Camera_Limit(ACZC_top, ACZC_bottom, ACZC_left, ACZC_right)
	
	# get half screen length... UNFINISHED
	#var half_screen_length = get_viewport().get_visible_rects().size / 2
	#global_position = global_position.clamp(\
	#(Vector2(ACZC_left + half_screen_length.x,\
	 #ACZC_top + half_screen_length.y)),\
	#(Vector2(ACZC_right - half_screen_length.x,\s
	 #ACZC_bottom - half_screen_length.y)))
	
	
	

func Sort_Active_CameraZone(zone_a:Area2D, zone_b:Area2D):
	# If A's priority is higher, move it before B
	return zone_a.zone_priority > zone_b.zone_priority

func Add_Active_CameraZone(zone:Area2D):
	ActiveCameraZones.append(zone)
	ActiveCameraZones.sort_custom(Sort_Active_CameraZone)
	
func Remove_Active_CameraZone(zone:Area2D):
	ActiveCameraZones.erase(zone)
	ActiveCameraZones.sort_custom(Sort_Active_CameraZone)



func  Set_Camera_Limit(target_top:float, target_bottom:float,\
 target_left:float, target_right:float,\
	Y_change_top:float, Y_change_bottom:float,\
	X_change_left:float, X_change_right:float):
	
	# Push Camera To Waypoint Start
	var camera_waypoints_children:Array[Node] = camera_waypoints.get_children()
	
	# If there are no waypoints, skip the waypoint push
	if not camera_waypoints_children.size() == 0:
		
		# Apply the distance formula to get the closest waypoint!
		# (the math I studied in school is finally getting used.. yay!)
		
		# REPLACE TS WITH Euclidean distance and vector2.distance_squared_to()
		var nearest_waypoint:Node2D = null
		var nearest_waypoint_distance:float = 99999999999.0
		for waypoint:Node2D in camera_waypoints_children:
			var waypoint_distance:float = sqrt(\
			(global_position.x - waypoint.global_position.x)\
			*(global_position.x - waypoint.global_position.x)\
			+(global_position.y - waypoint.global_position.y)\
			*(global_position.y - waypoint.global_position.y))
			
			if nearest_waypoint == null:
				nearest_waypoint = waypoint
				nearest_waypoint_distance = waypoint_distance
			else:
				if waypoint_distance < nearest_waypoint_distance:
					nearest_waypoint = waypoint
					nearest_waypoint_distance = waypoint_distance
		
		lookahead_camera_enabled = false
		
		
		# get a normalised vector to nearest waypoins
		#var nearest_waypoint_vector:Vector2 = nearest_waypoint.global_position\
		#- global_position
		var nearest_waypoint_vector:Vector2 = to_local(nearest_waypoint.global_position)\
		- position
		var normalized_nearest_waypoint_vector:Vector2 = nearest_waypoint_vector.normalized()
		var waypoint_target_offset = normalized_nearest_waypoint_vector * nearest_waypoint_distance
		var waypoint_tween:Tween = self.create_tween()
		#waypoint_tween.tween_property(self, "global_position", nearest_waypoint.global_position, 0.5)
		waypoint_tween.tween_property(self, "offset", waypoint_target_offset, 0.5)
		await waypoint_tween.finished
	
	# Push Camera To Waypoint End
	
	
	
	var X_tween_multiplyer:float = 1.0
	var Y_tween_multiplyer:float = 1.0
	
	if Y_change_top + Y_change_bottom > X_change_left + X_change_right:
		X_tween_multiplyer = (X_change_left + X_change_right)/(Y_change_top + Y_change_bottom)
	elif X_change_left + X_change_right > Y_change_top + Y_change_bottom:
		Y_tween_multiplyer = (Y_change_top + Y_change_bottom)/(X_change_left + X_change_right)
	
	
	var camera_tween:Tween = self.create_tween()
	camera_tween.tween_property(self, "limit_top", target_top, 1*Y_tween_multiplyer)
	camera_tween.parallel().tween_property(self, "limit_bottom", target_bottom, 1*Y_tween_multiplyer)
	camera_tween.parallel().tween_property(self, "limit_left", target_left, 1*X_tween_multiplyer)
	camera_tween.parallel().tween_property(self, "limit_right", target_right, 1*X_tween_multiplyer)
	
	camera_tween.finished.connect(_on_camera_tween_finished)
func _on_camera_tween_finished():
	var offset_tween:Tween = self.create_tween()
	offset_tween.tween_property(self, "offset", Vector2(0,0), 0.5)
	await offset_tween.finished
	lookahead_camera_enabled = true

#func _draw() -> void:
	#draw_line(Vector2(limit_left, limit_top), Vector2(limit_left, limit_bottom), "RED")
	#draw_line(Vector2(limit_right, limit_top), Vector2(limit_right, limit_bottom), "RED")
	#draw_line(Vector2(limit_left, limit_top), Vector2(limit_right, limit_top), "RED")
	#draw_line(Vector2(limit_left, limit_bottom), Vector2(limit_right, limit_bottom), "RED")
	
#func Set_camera_limit(zone_rect:Rect2i):
	#
	## THEORY TIME!!!!!!!! YAY!! (cries)
	#'''
	#SO, The camera first goes horizontal then starts moving diagonally..
	#It's cuz at first only the horizontal boundaries are pusing on it
	#but after a while the vertical ones catch up and start pushing too
	#SO, how do we fix that?
	#
	#'''
	#
	#
	#
	##Reset_Camera_Limit(true)
	##var camera_limit_tween = self.create_tween()
	###camera_position_tween.tween_property(self, "position", Vector2(zone_rect.get_center()) , 1)
	###camera_position_tween.tween_property(self, "position:x", zone_rect.get_center().x , 1)
	###camera_position_tween.parallel().tween_property(self, "position:y", zone_rect.get_center().y, 1)
	##camera_limit_tween.tween_property(self, "limit_left", zone_rect.position.x, 2)
	##camera_limit_tween.parallel().tween_property(self, "limit_right", zone_rect.end.x, 2)
	##camera_limit_tween.parallel().tween_property(self, "limit_top", zone_rect.position.y, 2)
	##camera_limit_tween.parallel().tween_property(self, "limit_bottom", zone_rect.end.y, 2)
	#
	##limit_left = zone_rect.position.x
	##limit_right = zone_rect.end.x
	##limit_top = zone_rect.position.y
	##limit_bottom = zone_rect.end.y
	#
#
#func Reset_Camera_Limit(value:bool):
	#if value == true:
		#limit_left = starting_limit_left
		#limit_right = starting_limit_right
		#limit_top = starting_limit_top
		#limit_bottom = starting_limit_bottom
