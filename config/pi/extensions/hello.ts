// Example Pi extension. Adds a /hello command. Extensions in this directory
// load automatically; edit from the host and run /reload inside Pi.
// Docs: https://pi.dev/docs/extensions
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
  pi.registerCommand("hello", {
    description: "Show a greeting",
    handler: async (name, ctx) => {
      ctx.ui.notify(`Hello, ${name || "world"}!`, "info");
    },
  });
}
