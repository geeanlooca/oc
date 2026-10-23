import { Plugin } from "@opencode/plugin/tui"

export default Plugin.define({
  id: "workspace.last-session",
  setup(context) {
    context.keymap.layer(() => ({
      mode: "global",
      commands: [
        {
          id: "workspace.session.last",
          title: "Open last session in this workspace",
          group: "Session",
          bind: "alt+o",
          palette: true,
          run() {
            const location = context.location ?? context.data.location.default()
            const session = context.data.session
              .list()
              .find((item) => !item.parentID && item.location.directory === location.directory)

            if (!session) {
              context.ui.toast.show({
                message: "No sessions in this workspace",
                variant: "info",
              })
              return
            }

            context.ui.router.navigate({ type: "session", sessionID: session.id })
          },
        },
      ],
      bindings: ["workspace.session.last"],
    }))
  },
})
