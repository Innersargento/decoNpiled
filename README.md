<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/logo-dark.png">
    <img src=".github/logo.png" alt="decoNpiled" width="600">
  </picture>
</h1>

A N+ reimplementation in Godot engine, Hobby experiment.

# alerts

- If you dislike AI use, do not use this project, since it is 100% LLM code and you may encounter issues.
- The assets used in the game should be provided with your dumped XBLA copy of the game.

# Tools used

- Godot Engine as the backend
- Claude Opus 5.6 for code and assets generation
- Godot MCP for Claude

# About

The original code is PPC ( Power PC ), so by using a LLM i could extract the game's main logic and put it in Godot, so essentially the game is neither emulated or recompiled, it's reimplemented using Godot's engine, taking advantage of its renderer, memory management and multi-platform compatibility.

# Features

 - All playable maps
 - Level Editor
 - Achievements
 - Linux, Android and Windows support
 - OpenGL or Vulkan, chosen in Settings (needs a restart). On the R36S, Vulkan depends on the system's driver; if it does not work, the game goes back to OpenGL by itself
 - R36S and similar handhelds, through PortMaster (`dev/build_r36s.sh`). This build also compiles a small C++ library for speed, so it needs `git` and `uv`; the first run downloads the tools and takes a few minutes
   





