# From the repository root, run Godot --headless --script art/blender/check_athlete.gd
extends SceneTree

const TICKS := {"RunSprint":30, "BikePedal":40, "SwimStroke":60, "TransitionAction":108, "Celebrate":90}
const SAMPLES := 120
var skeleton: Skeleton3D
var crank: Node3D
var max_pedal_error := 0.0
var min_clearance := INF
var kick_crossings := 0
var last_kick := 0.0

func joint(bone: String) -> Transform3D:
    return skeleton.get_bone_global_pose(skeleton.find_bone(bone))

func _initialize() -> void:
    call_deferred("verify")
    create_timer(5).timeout.connect(func(): quit(1))

func load_model(asset: String) -> Node:
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    var path := OS.get_environment("PWD") + "/art/exports/" + asset + ".glb"
    var error := document.append_from_file(path, state)
    assert(error == OK)
    var model := document.generate_scene(state, 60)
    root.add_child(model)
    return model

func check_swim(phase: float) -> bool:
    var hips := joint("Hips").origin
    var head := joint("Head").origin
    assert(hips.length() < .015 and absf(head.y - hips.y) < .05 and head.z > .62)
    var left := joint("Foot.L").origin
    var right := joint("Foot.R").origin
    assert(maxf(absf(left.y),absf(right.y)) < .20 and maxf(left.z,right.z) < -.79)
    var kick := left.y - right.y
    if phase > 0 and kick * last_kick < 0:
        kick_crossings += 1
    last_kick = kick
    if phase == .25 or phase == .75:
        var recovery := ".R" if phase == .25 else ".L"
        var pull := ".L" if phase == .25 else ".R"
        var elbow := joint("Forearm"+recovery).origin
        assert(joint("UpperArm"+recovery).origin.y - joint("UpperArm"+pull).origin.y > .16)
        assert(elbow.y > .25 and elbow.y - joint("Hand"+recovery).origin.y > .18)
        assert(joint("Hand"+pull).origin.y < -.40)
    if phase == 0 or phase == .5:
        var entry := ".L" if phase == 0 else ".R"
        assert(joint("Hand"+entry).origin.z > 1.0)
    return true

func check_run(sample: int) -> bool:
    for side in [".L", ".R"]:
        var wrist := joint("Hand"+side).origin
        var shoulder := joint("UpperArm"+side).origin
        var elbow := joint("Forearm"+side).origin
        var bend := rad_to_deg((shoulder-elbow).angle_to(wrist-elbow))
        min_clearance = minf(min_clearance, shoulder.y-wrist.y)
        assert(shoulder.y > wrist.y and bend > 60 and bend < 125)
    if sample % (SAMPLES / 8) == 0 and sample < SAMPLES:
        var hands := joint("Hand.L").origin.z - joint("Hand.R").origin.z
        var feet := joint("Foot.L").origin.z - joint("Foot.R").origin.z
        assert(hands * feet < 0)
        print("Run phase ", sample/float(SAMPLES), " wrist and ankle leads ", hands, " ", feet)
    return true

func check_bike(phase: float) -> bool:
    crank.rotation.x = TAU * phase
    assert(joint("Hips").origin.distance_to(Vector3(0,1.043,-.170)) < .005)
    for side in [".L", ".R"]:
        var s := 1 if side == ".L" else -1
        var pedal: Node3D = crank.get_node("PedalLeft" if s == 1 else "PedalRight")
        pedal.rotation.x = -crank.rotation.x
        var grip := Vector3(.195*s,.925,.590)
        var palm := joint("Hand"+side) * (Vector3.UP*.088)
        var rest := skeleton.get_bone_global_rest(skeleton.find_bone("Foot"+side))
        var sole := joint("Foot"+side) * (rest.basis.inverse() * Vector3(0,-.102,.105))
        # The top of the platform sits 11 mm above its spindle.
        max_pedal_error = maxf(max_pedal_error,sole.distance_to(pedal.global_position + Vector3.UP*.011))
        assert(grip.distance_to(palm) < .005 and max_pedal_error < .008)
    return true

func verify() -> void:
    var model := load_model("athlete_rig")
    crank = load_model("road_bike").get_node("RoadBike/Crankset")
    skeleton = model.get_node("ARM_Athlete/Skeleton3D")
    assert(skeleton.get_bone_count() == 20)
    for name in ["AthleteMesh", "AeroHelmetMesh", "SwimCapMesh"]:
        var mesh: Node = skeleton.get_node(name)
        assert(mesh.skin != null and mesh.skin.get_bind_count() == 20)
    var player: AnimationPlayer = model.get_node("AnimationPlayer")
    assert(player.get_animation_list().size() == TICKS.size())
    for clip in TICKS:
        assert(player.has_animation(clip))
        player.play(clip)
        var duration := player.current_animation_length
        assert(is_equal_approx(duration * 60, TICKS[clip]))
        print(clip, " ", duration)
        var moving := false
        var start: Array[Transform3D] = []
        for i in range(SAMPLES+1):
            var phase := i / float(SAMPLES)
            player.seek(phase * duration, true)
            skeleton.force_update_all_bone_transforms()
            assert(joint("Root").is_equal_approx(skeleton.get_bone_global_rest(skeleton.find_bone("Root"))))
            for j in skeleton.get_bone_count():
                var pose := skeleton.get_bone_global_pose(j)
                assert(pose.is_finite())
                if i == 0:
                    start.append(pose)
                elif i < SAMPLES:
                    moving = moving or pose.origin.distance_to(start[j].origin) > .01
                elif clip != "Celebrate":
                    assert(pose.origin.distance_to(start[j].origin) < .001)
                    assert(pose.basis.get_rotation_quaternion().angle_to(start[j].basis.get_rotation_quaternion()) < .005)
            match clip:
                "RunSprint": assert(check_run(i))
                "BikePedal": assert(check_bike(phase))
                "SwimStroke": assert(check_swim(phase))
        assert(moving)
    assert(kick_crossings == 6)
    print("Minimum wrist clearance ", min_clearance, " m, max pedal error ", max_pedal_error,
        " m, flutter crossings ", kick_crossings)
    quit()
