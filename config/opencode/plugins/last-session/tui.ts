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
          async run() {
            const location = context.location ?? context.data.location.default()
            const response = await context.client.session
              .list({
                directory: location.directory,
                limit: 1,
                order: "desc",
                parentID: null,
              })
              .catch(() => undefined)

            if (!response) {
              context.ui.toast.show({
                message: "Could not load sessions",
                variant: "error",
              })
              return
            }

            const session = response.data?.[0]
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
