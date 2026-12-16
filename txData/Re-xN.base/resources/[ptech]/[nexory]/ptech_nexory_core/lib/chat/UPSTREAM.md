# FiveM chat

The runtime files in this directory come from the FXServer citizen/system_resources/chat bundled with Re:xN. Original author is Cfx.re. Nexory Core hosts the chat Lua scripts and NUI. The `[nexory]/[lib]/chat` resource forwards the standard exports to Core. The server can select `ptech_nexory_chat` at boot or when it starts during a session. After selection, input remains assigned to that provider and is locked while it is stopped.

[Cfx.re source and license](https://github.com/citizenfx/fivem)
