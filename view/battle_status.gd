extends Node3D
## 附着在受招者身上。种子和毒不依赖受招者的角色或玩家编号。
const Art := preload("battle_relic.gd")
const Fx := preload("battle_fx.gd")

var roots: MeshInstance3D
var poison: MeshInstance3D
var seeds: Array[MeshInstance3D] = []


func _init(capacity: int) -> void:
	var bind := Art.new()
	bind.vines(9, 1.28)
	roots = bind.bake(self)
	roots.scale = Vector3(0.68, 1, 0.68)
	var fumes := Art.new()
	for i in 13:
		var dir := Vector3.BACK.rotated(Vector3.UP, TAU * i / 13)
		var at := dir * 0.63 + Vector3.UP * (0.12 + 0.12 * (i % 5))
		var height := Vector3.UP * (0.35 + 0.47 * absf(sin(i * 2.1)))
		var side := Vector3.UP.cross(dir)
		fumes.strand(at, at + height * 0.45 + side * 0.32, at + height * 0.6 - side * 0.14,
			at + height, side * 0.08, Art.VENOM)
		fumes.shard(at + height, at + height + Vector3.UP * 0.17, side * 0.074, Art.VENOM)
	poison = fumes.bake(self)
	Fx.arc(poison, Art.VENOM, 0.06, 4.85, true).position.y = 0.05
	for i in capacity:
		var gem := Art.new()
		for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			gem.shard(Vector3.DOWN * 0.13, Vector3.UP * 0.18, axis * 0.12, Art.VINE)
		seeds.append(gem.bake(self))


func sync(f: FighterState) -> void:
	roots.visible = f.action == &"rooted"
	roots.rotation.y = f.action_frame * 0.035
	poison.visible = f.poison_timer > 0
	poison.rotation.y = f.poison_timer * 0.045
	poison.scale.y = 0.88 + sin(f.poison_timer * 0.18) * 0.17
	for i in seeds.size():
		var node := seeds[i]
		node.visible = i < f.seeds
		if not node.visible:
			continue
		node.rotation.y = f.seed_timer * 0.05
		node.position = Vector3(0.27 * (i - (f.seeds - 1) * 0.5), 2.2 + 0.035 * sin(f.seed_timer * 0.14 + i), 0)
