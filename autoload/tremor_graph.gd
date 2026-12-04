extends Node
## Autoload. Hand-placed tremor graph (Spec C): ~25 ground zones, edges only where ground
## physically connects. All-pairs distances are precomputed on load (the cave is static).
## The cave builds the node and edge data; this class only does the maths.

var cave: Node3D
var _names: Array = []
var _index: Dictionary = {}
var _center: Array = []
var _mult: PackedFloat32Array = PackedFloat32Array()
var _dist: Array = []

func load_from_cave(c: Node3D) -> void:
	cave = c
	var nodes: Dictionary = c.tremor_nodes
	_names = nodes.keys()
	_index.clear()
	_center.clear()
	_mult = PackedFloat32Array()
	for i in _names.size():
		var n: Dictionary = nodes[_names[i]]
		_index[_names[i]] = i
		_center.append(n["pos"])
		_mult.append(n["mult"])
	var count := _names.size()
	var adj: Array = []
	for i in count:
		adj.append([])
	for e in c.tremor_edges:
		var a: int = _index[e[0]]
		var b: int = _index[e[1]]
		var w := _flat(_center[a], _center[b]) * (_mult[a] + _mult[b]) * 0.5
		adj[a].append([b, w])
		adj[b].append([a, w])
	_dist.clear()
	for src in count:
		_dist.append(_dijkstra(src, adj, count))

func _dijkstra(src: int, adj: Array, count: int) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(count)
	d.fill(INF)
	var done := PackedByteArray()
	done.resize(count)
	d[src] = 0.0
	for _step in count:
		var u := -1
		var best := INF
		for i in count:
			if done[i] == 0 and d[i] < best:
				best = d[i]
				u = i
		if u < 0:
			break
		done[u] = 1
		for edge in adj[u]:
			var nd: float = d[u] + edge[1]
			if nd < d[edge[0]]:
				d[edge[0]] = nd
	return d

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## Effective ground distance from an event origin to a listener, or INF when the two
## points are on unconnected ground (across water or a gap) or off the graph.
func ground_d_eff(origin: Vector3, listener: Vector3) -> float:
	if cave == null:
		return INF
	var a: String = cave.tremor_node_at(origin)
	var b: String = cave.tremor_node_at(listener)
	if a == "" or b == "":
		return INF
	var ia: int = _index[a]
	var ib: int = _index[b]
	if ia == ib:
		return _flat(origin, listener) * _mult[ia]
	var d: float = _dist[ia][ib]
	if is_inf(d):
		return INF
	return d + _flat(origin, _center[ia]) * _mult[ia] + _flat(listener, _center[ib]) * _mult[ib]

func node_count() -> int:
	return _names.size()
