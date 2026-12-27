# Shared Bash code

Declare action requirements in `dependencies.sh`. For each server command, pass the space-separated list of tools as the third argument to `po_server_cmd`, including every stage of pipelines, loops and nested commands. Elevation is inferred from the privilege. Use the `compose` marker alongside `docker` for the Compose plugin. Check optional requirements only after the user chooses the corresponding step.

`common.sh` handles catalogs, prompts, privileges and formatting. `keyboard.sh` reads terminal keys and highlights the current selection. `menu.sh` lays out headings, rows, tags and shortcuts. Use `po_menu_line` for line breaks between selectable rows so the cursor stays aligned.

`actions.sh` defines menu groups, search terms and shared destinations. Register an action in its main group before adding shortcuts elsewhere. Use `nav_ID` for a menu-specific label and `hint_ID` for an optional explanation in all seven catalogs.

For internal screens, call `po_menu_header` with the current label, purpose, optional metadata and parent labels from the outermost level inwards. Pass plain text. Use `screen_ID` for a purpose that is specific to the header, or reuse a suitable `why_ID` or `hint_ID`. Only row hints participate in action search. The frame occupies `PO_HEADER_ROWS` terminal lines before the selectable rows. Redirected menus keep their plain titles.

`overview.sh` reads host metrics. `security.sh` maintains session results. The other libraries support archive publication, certificate validation and profile generation. Use the [launchers](../bin/README.md) or standalone tools as public entry points.
