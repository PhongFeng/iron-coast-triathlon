# Run from the repository root with Godot --headless --script art/blender/check_athlete.gd
extends SceneTree

var skeleton: Skeleton3D

func joint(bone: String) -> Transform3D:
    return skeleton.get_bone_global_pose(skeleton.find_bone(bone))

func _initialize() -> void:
    call_deferred("verify")
    # Abort on a failed assertion instead of leaving a headless process open.
    create_timer(5).timeout.connect(func(): quit(1))

func verify() -> void:
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    var error := document.append_from_file(OS.get_environment("PWD") + "/art/exports/athlete_rig.glb", state)
    assert(error == OK)
    var model := document.generate_scene(state, 60)
    root.add_child(model)
    skeleton = model.find_child("*Skeleton*", true, false)
    var player: AnimationPlayer = model.find_child("*AnimationPlayer*", true, false)
    print(player.get_animation_list())
    var ticks := {"RunSprint":30, "BikePedal":40, "SwimStroke":60, "TransitionAction":108, "Celebrate":90}
    for clip in ticks:
        assert(player.has_animation(clip))
        player.play(clip)
        var duration := player.current_animation_length
        assert(is_equal_approx(duration * 60, ticks[clip]))
        print(clip, " ", duration)
        var moving := false
        var start: Array[Transform3D] = []
        for i in range(9):
            var phase := i / 8.0
            player.seek(phase * duration, true)
            skeleton.force_update_all_bone_transforms()
            assert(joint("Root").origin.length() < .0001)
            for j in skeleton.get_bone_count():
                var pose := skeleton.get_bone_global_pose(j)
                if i == 0:
                    start.append(pose)
                elif i < 8:
                    moving = moving or pose.origin.distance_to(start[j].origin) > .01
                elif clip != "Celebrate":
                    assert(pose.origin.distance_to(start[j].origin) < .001)
                    assert(pose.basis.get_rotation_quaternion().angle_to(start[j].basis.get_rotation_quaternion()) < .005)
            if i == 8:
                continue
            var values := []
            for side in [".L", ".R"]:
                var s := 1 if side == ".L" else -1
                var wrist := joint("Hand"+side).origin
                if clip == "RunSprint":
                    var shoulder := joint("UpperArm"+side).origin
                    var elbow := joint("Forearm"+side).origin
                    var bend := rad_to_deg((shoulder-elbow).angle_to(wrist-elbow))
                    assert(shoulder.y > wrist.y and bend > 60 and bend < 125)
                    values.append([shoulder.y-wrist.y, bend, wrist.z, joint("Foot"+side).origin.z])
                if clip == "BikePedal":
                    var grip := Vector3(.195*s,.925,.590)
                    var pedal := Vector3(.105*s,.270+.170*s*cos(TAU*phase),.170*s*sin(TAU*phase))
                    var palm := wrist + (joint("Hand"+side).basis * Vector3.UP)*.088
                    var rest := skeleton.get_bone_global_rest(skeleton.find_bone("Foot"+side))
                    # Rest ankle to ball of the shoe in glTF axes, then into foot space.
                    var sole := joint("Foot"+side) * (rest.basis.inverse() * Vector3(0,-.102,.105))
                    assert(grip.distance_to(palm) < .05 and pedal.distance_to(sole) < .05)
                    assert(joint("Hips").origin.distance_to(Vector3(0,1.043,-.170)) < .005)
                    values.append([grip.distance_to(palm),pedal.distance_to(sole)])
            if clip == "RunSprint":
                # Foremost wrist and foremost ankle must be on opposite sides.
                assert((values[0][2]-values[1][2]) * (values[0][3]-values[1][3]) < 0)
            if values:
                print(i, " ", values)
        assert(moving)
    quit()
