Alternative for autopilot.md, "The diagram": write the deployment's descriptor for the reader to drop on
the hosted inspector page. Rejected (see the report). Needs `JSON` in docs/Project.toml (JSON.jl is
in the root Manifest only if some member depends on it; check before adopting) and an install line.

```@example autopilot
import Redstone: descriptor
import JSON

write("autopilot.json", JSON.json(descriptor(deployment)))
```

The block's output is the byte count. The reader opens
https://e271828e.github.io/RedstoneInspector.jl/ and drops the file, or presses Cmd-O. Whether the
hosted page accepts a descriptor of this format_version was not checked.
