# GPU memory for local AI (integrated AMD GPUs)

DX edition and up. Command: `starhaven-gpu-memory`. Menu: Trigger > Hardware > GPU Memory for AI.

An integrated AMD GPU has only a small memory reservation from the BIOS (often
512 MB). Everything else is system RAM that it borrows while it needs it. The
kernel lets it borrow at most half of the RAM. For local models (llama.cpp on
Vulkan) a higher limit lets bigger models fit.

- `starhaven-gpu-memory status`: what the machine has and what is set
- `starhaven-gpu-memory auto`: the system keeps 16 GiB or 20 % of the RAM,
  whichever is more; the GPU may use the rest. With 32 GiB or less nothing changes.
- `starhaven-gpu-memory set <GiB>`: your own value; at least 8 GiB stay for the system
- `starhaven-gpu-memory reset`: back to the kernel's default

A change applies after a reboot. On the first boot of a machine whose only GPU
is an integrated AMD one, `auto` is applied once; it takes effect from the
second boot. A later `set` or `reset` is never overwritten.

Good to know:

- Nothing is reserved. The GPU takes the memory only while a model uses it.
- With a very large model loaded, little RAM is left for other apps. If the
  system feels tight, set a lower value.
- A bigger limit lets bigger models fit. Speed depends on the laptop's memory
  bandwidth, so very large models run slowly.

How it works: the limit is the `ttm` kernel module's `pages_limit` (4 KiB
pages), written to `/etc/modprobe.d/starhaven-gpu-memory.conf`. `ttm` and the
GPU driver load from the system, not from the initramfs, so the file is read.
An integrated AMD GPU is recognised by its place on the PCI bus: it shares its
slot with the processor's own devices. Machines with a second GPU are left alone.
