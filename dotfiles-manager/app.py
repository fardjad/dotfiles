#!/usr/bin/env python3
"""Interactive frontend for the dotfiles module lifecycle scripts."""

from __future__ import annotations

import os
import re
import shlex
import sys
import tempfile
import traceback
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import ClassVar

from manager import (
    BatchPlan,
    LogGuard,
    Module,
    SessionLog,
    command_for,
    discover_modules,
    plan_batch,
    run_interactive,
    run_planned_batch,
)
from rich.text import Text
from textual import on
from textual.app import App, ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.screen import ModalScreen
from textual.widgets import (
    Button,
    Footer,
    Header,
    Input,
    Label,
    Markdown,
    OptionList,
    Static,
    TabbedContent,
    TabPane,
    TextArea,
)

ROOT = Path(__file__).resolve().parent.parent
WARNING_LINE = re.compile(
    r"\[\s*\?\?\s*\]|\b(?:warn(?:ing)?|error|failure|fail(?:ed)?|missing|unable|denied|"
    r"requires?|please|manual|attention|not found|not installed|skip(?:ped|ping)|"
    r"restart|reboot|review|follow|action|run|check)\b",
    re.IGNORECASE,
)


@dataclass
class Operation:
    cwd: Path
    module: Module
    action: str
    command: list[str]
    log_path: Path
    session: SessionLog


@dataclass
class Result:
    module_name: str
    action: str
    timestamp: datetime
    log_path: Path | None
    exit_code: int | None
    error: str | None
    output: str
    read_error: str | None = None
    unrun: tuple[str, ...] = ()
    skipped: tuple[str, ...] = ()

    def summary(self) -> str:
        if self.error:
            status = f"Launch or execution error: {self.error}"
        elif self.exit_code == 0:
            status = "Script exited 0. This does not verify that every requested change succeeded."
        else:
            status = f"Script failed (exit {self.exit_code}). Review the output and correct the reported problem before retrying."
        if self.read_error:
            status += f"\nCould not read captured output: {self.read_error}"
        path = str(self.log_path) if self.log_path else "not created"
        shell_note = " Shell changes affect new Zsh sessions only." if self.action in {"enable", "disable"} else ""
        unrun_note = f"\nBatch stopped; unrun targets: {', '.join(self.unrun)}" if self.unrun else ""
        skipped_note = f"\nSkipped targets: {'; '.join(self.skipped)}" if self.skipped else ""
        return (
            f"{self.action.title()} {self.module_name} — {status}{shell_note}{unrun_note}{skipped_note}\n"
            f"Private output log: {path}\n"
            "Review the full output for warnings and follow-up actions. Output written directly to the terminal is not captured. "
            "Logs may contain sensitive script output."
        )

    def highlights(self) -> str:
        lines = [line for line in self.output.splitlines() if WARNING_LINE.search(line)]
        if lines:
            return "\n".join(lines)
        return "No lines were highlighted. Warnings and user actions may not be detected; review the full output."


@dataclass
class Batch:
    cwd: Path
    plan: BatchPlan
    prior_results: list[Result]
    session: SessionLog


def log_directory() -> Path:
    """Prepare the private directory shared by manager logs."""
    state = os.environ.get("XDG_STATE_HOME", "")
    state_home = Path(state) if state and Path(state).is_absolute() else Path.home() / ".local" / "state"
    directory = state_home / "dotfiles" / "dotfiles-manager"
    if directory.is_symlink():
        raise OSError(f"Refusing symlink for private log directory: {directory}")
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.chmod(directory, 0o700)
    return directory


def new_log(prefix: str = "operation-") -> Path:
    """Create a private, unique session or operation log."""
    directory = log_directory()
    fd, name = tempfile.mkstemp(prefix=prefix, suffix=".log", dir=directory)
    try:
        os.fchmod(fd, 0o600)
    finally:
        os.close(fd)
    return Path(name)


def execute(operation: Operation) -> Result:
    code = None
    error = None
    try:
        code = run_interactive(operation.command, operation.cwd, operation.log_path, operation.session)
    except Exception as exc:  # noqa: BLE001 — Report any operation failure as a result.
        error = str(exc) or type(exc).__name__

    output = ""
    read_error = None
    try:
        raw_output = operation.log_path.read_text(encoding="utf-8", errors="replace")
        output = Text.from_ansi(raw_output).plain.replace("\r", "\n")
    except (OSError, UnicodeError) as exc:
        read_error = str(exc) or type(exc).__name__
    return Result(
        module_name=operation.module.name,
        action=operation.action,
        timestamp=datetime.now(),  # noqa: DTZ005 — Result timestamps are local and naive.
        log_path=operation.log_path,
        exit_code=code,
        error=error,
        output=output,
        read_error=read_error,
    )


def module_documentation(root: Path, module: Module) -> str:
    """Read this module's reference, README, or uniquely matching catalog section."""
    reference = root / "docs/user/reference/modules" / f"{module.name}.md"
    readme = module.directory / "README.md"
    documents = []
    for path in (reference, readme):
        if path.is_file():
            try:
                documents.append(path.read_text(encoding="utf-8"))
            except (OSError, UnicodeError) as exc:
                documents.append(f"Could not read module documentation {path}: {exc}")
    if documents:
        return "\n\n---\n\n".join(documents)

    catalog = root / "docs/user/reference/modules.md"
    try:
        entries = re.findall(r"^\s*-\s+\[([^]]+)\]\(([^)]+)\)", catalog.read_text(encoding="utf-8"), re.MULTILINE)
    except FileNotFoundError:
        return "No module-specific documentation is available."
    except (OSError, UnicodeError) as exc:
        return f"Could not read module documentation catalog {catalog}: {exc}"
    words = re.findall(r"[\w]+", module.name.casefold())
    matches = [(label, link) for label, link in entries if re.findall(r"[\w]+", label.casefold()) == words]
    if len(matches) != 1:
        return "No module-specific documentation is available."
    link, _, anchor = matches[0][1].partition("#")
    target = (catalog.parent / link).resolve()
    if not target.is_relative_to(root.resolve()) or target.suffix != ".md":
        return "No module-specific documentation is available."
    try:
        content = target.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as exc:
        return f"Could not read module documentation {target}: {exc}"
    if not anchor:
        return content
    lines = content.splitlines(keepends=True)
    start = None
    level = 0
    fence = None
    for index, line in enumerate(lines):
        fence_match = re.match(r"^\s*(`{3,}|~{3,})", line)
        if fence_match:
            token = fence_match.group(1)
            if fence is None:
                fence = token
            elif token[0] == fence[0] and len(token) >= len(fence):
                fence = None
            continue
        if fence is not None:
            continue
        heading = re.match(r"^(#{1,6})\s+(.+?)\s*#*\s*$", line)
        if not heading:
            continue
        if start is not None and len(heading.group(1)) <= level:
            return "".join(lines[start:index])
        slug = re.sub(r"[^\w\s-]", "", heading.group(2).casefold()).strip().replace(" ", "-")
        if start is None and slug == anchor:
            start = index
            level = len(heading.group(1))
    return (
        "".join(lines[start:]) if start is not None else f"Documentation section #{anchor} was not found in {target}."
    )


def run_batch(batch: Batch) -> list[Result]:
    """Run the confirmed operations in order, stopping at the first failure."""

    def run_one(module: Module, action: str) -> tuple[Result, bool]:
        message = f"Running {action} for {module.name}. Script output follows; respond to terminal prompts as needed."
        print(f"\n{message}\n", flush=True)
        try:
            batch.session.write(f"\n[{datetime.now().astimezone().isoformat(timespec='seconds')}] {message}\n")
            command = command_for(batch.cwd, module, action)
            batch.session.write(f"Working directory: {batch.cwd}\nCommand: {shlex.join(command)}\nOutput:\n")
            log_path = new_log()
            result = execute(Operation(batch.cwd, module, action, command, log_path, batch.session))
        except Exception as exc:  # noqa: BLE001 — Stop the batch on any operation failure.
            result = Result(module.name, action, datetime.now(), None, None, str(exc) or type(exc).__name__, "")  # noqa: DTZ005 — Preserve local naive timestamps.
        summary = f"\n{result.summary()}\n\nHighlighted lines:\n{result.highlights()}\n"
        try:
            batch.session.write(summary)
        except OSError as exc:
            result.error = f"{result.error + '; ' if result.error else ''}Could not write session log: {exc}"
            summary = f"\n{result.summary()}\n\nHighlighted lines:\n{result.highlights()}\n"
        print(summary, flush=True)
        return result, not result.error and result.exit_code == 0 and not result.read_error

    outcome = run_planned_batch(batch.plan, run_one)
    if outcome.completed:
        last = outcome.completed[-1]
        last.unrun = tuple(f"{module.name} ({action})" for module, action in outcome.unrun)
        last.skipped = tuple(f"{module.name} ({action}): {reason}" for module, action, reason in outcome.skipped)
        if last.unrun or last.skipped:
            try:
                batch.session.write(f"\n{last.summary()}\n")
            except OSError as exc:
                last.error = f"{last.error + '; ' if last.error else ''}Could not write session log: {exc}"
            print(f"\n{last.summary()}", flush=True)
    return outcome.completed


def batch_description(plan: BatchPlan) -> str:
    lines = ["Operations will run in this order:"]
    for module, action in plan.operations:
        if action in {"install", "upgrade"}:
            upgrade = module.directory / "upgrade.sh"
            script = (
                "upgrade.sh" if action == "upgrade" and (upgrade.exists() or upgrade.is_symlink()) else "install.sh"
            )
            suffix = f" using {script}"
            if action == "upgrade" and script == "install.sh":
                suffix += " (fallback; may not upgrade every tool)"
        elif action == "uninstall":
            suffix = " using uninstall.sh"
        else:
            suffix = " shell integration only"
        lines.append(f"- {module.name}: {action.title()}{suffix}")
    if plan.skipped:
        lines.append("\nNot applicable; these targets will be skipped:")
        lines.extend(f"- {module.name}: {action.title()} — {reason}" for module, action, reason in plan.skipped)
    if not plan.operations:
        lines.append("\nNo selected targets are applicable; nothing will run.")
    elif any(action == "uninstall" for _, action in plan.operations):
        lines.append(
            "\nUninstallers may remove pre-existing tools and casks may alter user data or system files. Review each uninstaller."
        )
    if any(action in {"enable", "disable"} for _, action in plan.operations):
        lines.append("\nShell changes affect new Zsh sessions only; they do not install or remove tools.")
    if any(action in {"install", "upgrade", "uninstall"} for _, action in plan.operations):
        lines.append("\nScripts control their changes and may request administrator authentication.")
    if plan.operations:
        lines.append("\nExecution stops at the first failure; remaining targets will be reported as unrun.")
    if plan.handoff:
        lines.append(
            "\nThe manager will close before the whole batch; its own operation runs last. Results will be reported in the terminal."
        )
    return "\n".join(lines)


class ConfirmOperation(ModalScreen[bool]):
    BINDINGS: ClassVar[list[tuple[str, str, str]]] = [("escape", "cancel", "Cancel")]

    def __init__(self, description: str, action: str, allowed: bool = True) -> None:
        super().__init__()
        self.description = description
        self.operation_action = action
        self.allowed = allowed

    def compose(self) -> ComposeResult:
        with Vertical(id="confirm-dialog"):
            yield Label("Confirm operation", id="confirm-title")
            with VerticalScroll(id="confirm-scroll"):
                yield Static(Text(self.description))
            with Horizontal(id="confirm-buttons"):
                yield Button("Cancel", id="cancel", variant="primary")
                yield Button(
                    self.operation_action.title(),
                    id="confirm",
                    variant="error" if self.operation_action == "uninstall" else "warning",
                    disabled=not self.allowed,
                )

    def on_mount(self) -> None:
        self.query_one("#cancel", Button).focus()

    @on(Button.Pressed)
    def button_pressed(self, event: Button.Pressed) -> None:
        self.dismiss(event.button.id == "confirm")

    def action_cancel(self) -> None:
        self.dismiss(False)


class HelpScreen(ModalScreen[None]):
    BINDINGS: ClassVar[list[Binding]] = [
        Binding("escape", "close", "Close"),
        Binding("question_mark", "close", "Close", show=False),
        Binding("f1", "close", "Close", show=False),
    ]

    def compose(self) -> ComposeResult:
        with Vertical(id="help-dialog"):
            yield Label("Keyboard shortcuts", id="help-title")
            with VerticalScroll(id="help-scroll"):
                yield Static(
                    Text(
                        "? / F1      Help; Esc closes this dialog\n"
                        "Tab         Move between controls\n"
                        "j / k       Move through lists or scroll content\n"
                        "g / G       First / last item or top / bottom\n"
                        "h / l       Focus list / details pane\n"
                        "Space / Enter  Toggle module selection\n"
                        "/ / Ctrl+G  Search; Esc leaves the filter\n"
                        "F2 / F3     Modules / history\n"
                        "Ctrl+O      Install or upgrade\n"
                        "Ctrl+P      Uninstall\n"
                        "Ctrl+T      Toggle shell integration\n"
                        "Ctrl+N / Ctrl+L  Select visible / clear selection\n"
                        "Ctrl+R / Ctrl+Q  Refresh / quit\n"
                        "F4 / F5     Command palette / session log path\n\n"
                        "? works outside text fields; F1 works in them.\n"
                        "Module actions work on the Modules tab and open confirmation."
                    )
                )
            yield Button("Close", id="close-help", variant="primary")

    @on(Button.Pressed, "#close-help")
    def close_pressed(self) -> None:
        self.dismiss()

    def action_close(self) -> None:
        self.dismiss()


class SessionLogScreen(ModalScreen[None]):
    BINDINGS: ClassVar[list[Binding]] = [
        Binding("escape", "close", "Close"),
        Binding("f5", "close", "Close", show=False),
    ]

    def __init__(self, path: Path) -> None:
        super().__init__()
        self.path = path

    def compose(self) -> ComposeResult:
        with Vertical(id="log-dialog"):
            yield Label("Session log", id="log-title")
            with VerticalScroll(id="log-scroll"):
                yield Static(Text(str(self.path), overflow="fold"))
            yield Static("Review the log for sensitive output before sharing.")
            yield Button("Close", id="close-log", variant="primary")

    @on(Button.Pressed, "#close-log")
    def close_pressed(self) -> None:
        self.dismiss()

    def action_close(self) -> None:
        self.dismiss()


class VimOptionList(OptionList):
    BINDINGS: ClassVar[list[Binding]] = [
        Binding("j", "cursor_down", "Down", show=False),
        Binding("k", "cursor_up", "Up", show=False),
        Binding("g", "first", "First", show=False),
        Binding("G", "last", "Last", show=False),
    ]


class VimScroll(VerticalScroll):
    BINDINGS: ClassVar[list[Binding]] = [
        Binding("j", "scroll_down", "Down", show=False),
        Binding("k", "scroll_up", "Up", show=False),
        Binding("g", "scroll_home", "Top", show=False),
        Binding("G", "scroll_end", "Bottom", show=False),
    ]


class VimTextArea(TextArea):
    BINDINGS: ClassVar[list[Binding]] = [
        Binding("j", "cursor_down", "Down", show=False, priority=True),
        Binding("k", "cursor_up", "Up", show=False, priority=True),
        Binding("g", "scroll_home", "Top", show=False, priority=True),
        Binding("G", "scroll_end", "Bottom", show=False, priority=True),
        Binding("h", "app.focus_pane('left')", "List", show=False, priority=True),
        Binding("l", "app.focus_pane('right')", "Details", show=False, priority=True),
        Binding("slash", "app.search", "Search", show=False, priority=True),
    ]


class FilterInput(Input):
    BINDINGS: ClassVar[list[Binding]] = [Binding("escape", "app.show_modules", "Close filter", show=False)]


class ModuleOptionList(VimOptionList):
    BINDINGS: ClassVar[list[Binding]] = [Binding("space", "select", "Select", show=False)]


class ModuleManager(App[Batch | None]):
    CSS_PATH = "app.tcss"
    TITLE = "Dotfiles Module Manager"
    COMMAND_PALETTE_BINDING = "f4"
    BINDINGS: ClassVar[list[Binding | tuple[str, str, str]]] = [
        Binding("question_mark", "show_help", "Help", key_display="?"),
        Binding("f1", "show_help", "Help", show=False),
        Binding("f5", "show_session_log", "Log"),
        ("ctrl+g", "search", "Search"),
        Binding("slash", "search", "Search", show=False),
        Binding("h", "focus_pane('left')", "List", show=False),
        Binding("l", "focus_pane('right')", "Details", show=False),
        ("f2", "show_modules", "Modules"),
        ("f3", "show_history", "History"),
        ("ctrl+r", "refresh_modules", "Refresh"),
        ("ctrl+q", "quit", "Quit"),
        Binding("ctrl+o", "press_button('install-upgrade')", "Install / upgrade", show=False),
        Binding("ctrl+p", "press_button('uninstall')", "Uninstall", show=False),
        Binding("ctrl+t", "press_button('toggle-integration')", "Toggle integration", show=False),
        Binding("ctrl+n", "press_button('select-visible')", "Select visible", show=False),
        Binding("ctrl+l", "press_button('clear-selection')", "Clear selection", show=False),
    ]

    def __init__(self, root: Path = ROOT) -> None:
        super().__init__()
        self.root = root
        self.log_guard = LogGuard(log_directory())
        try:
            self.session = SessionLog(new_log("session-"), self.root)
            self.session.write(f"Started: {datetime.now().astimezone().isoformat(timespec='seconds')}\n")
        except BaseException:
            self.log_guard.close()
            raise
        self.modules: list[Module] = []
        self.filtered: list[Module] = []
        self.selected: Module | None = None
        self.selected_names: set[str] = set()
        self.history: list[Result] = []

    def compose(self) -> ComposeResult:
        yield Header()
        with TabbedContent(initial="modules", id="views"):
            with TabPane("Modules", id="modules"):
                yield Static(
                    "j/k or Up/Down highlights; Space or Enter toggles selection. h/l focuses list/details; / searches. With no marks, the highlight is the target.",
                    id="navigation",
                )
                with Horizontal(id="module-layout"):
                    with Vertical(id="module-list-pane"):
                        yield Label("Filter modules")
                        yield FilterInput(placeholder="Type a module name", id="filter")
                        yield Label("Modules (x = selected)")
                        yield ModuleOptionList(id="module-list")
                        with Vertical(id="selection-controls"):
                            yield Button("Select visible", id="select-visible")
                            yield Button("Clear selection", id="clear-selection")
                    with VimScroll(id="module-details-pane"):
                        yield Static("Select a module.", id="module-details")
                        with Horizontal(classes="action-row"):
                            yield Button("Install", id="install-upgrade", variant="primary")
                            yield Button("Uninstall", id="uninstall", variant="error")
                        yield Static("Shell integration only (new Zsh sessions)", id="shell-hint")
                        with Horizontal(classes="action-row"):
                            yield Button("Toggle", id="toggle-integration")
                        yield Markdown("", id="module-documentation")
                yield Static("", id="module-status")
            with TabPane("History & output", id="history"):
                yield Static(
                    "j/k or Up/Down selects a run. h/l focuses list/output; Tab moves between result fields.",
                    id="history-navigation",
                )
                with Horizontal(id="history-layout"):
                    with Vertical(id="history-list-pane"):
                        yield Label("Session runs")
                        yield VimOptionList(id="history-list")
                        yield Button("Clear history", id="clear-history")
                    with Vertical(id="result-pane"):
                        yield VimTextArea("No operations in history.", read_only=True, id="result-summary")
                        yield Label("Highlighted warnings and possible user actions")
                        yield VimTextArea("", read_only=True, id="highlights")
                        yield Label("Full captured stdout and stderr")
                        yield VimTextArea("", read_only=True, id="output")
        yield Footer()

    def on_mount(self) -> None:
        self.refresh_modules()
        self.query_one("#module-list", OptionList).focus()

    def refresh_modules(self) -> None:
        previous = self.selected.name if self.selected else None
        try:
            self.modules = [
                module for module in discover_modules(self.root) if module.name != Path(__file__).resolve().parent.name
            ]
        except Exception as exc:  # noqa: BLE001 — Keep discovery failures visible in the UI.
            self.modules = []
            self.query_one("#module-status", Static).update(
                Text(f"Module discovery failed: {exc}. Check the reported path and refresh (Ctrl+R).")
            )
            self.log_event(f"\nModule discovery failed: {exc}\n")
        else:
            self.selected_names.intersection_update(module.name for module in self.modules)
            self.query_one("#module-status", Static).update(
                Text(
                    f"{len(self.modules)} modules discovered. Records are historical, not live package detection; shell integration is tracked separately."
                )
            )
        self.filter_modules(previous)

    def filter_modules(self, preferred: str | None = None) -> None:
        query = self.screen_stack[0].query_one("#filter", Input).value.casefold().strip()
        self.filtered = [module for module in self.modules if query in module.name.casefold()]
        options = self.screen_stack[0].query_one("#module-list", OptionList)
        options.clear_options()
        options.add_options(
            Text(
                f"[{'x' if module.name in self.selected_names else ' '}] {module.name}{' [recorded]' if module.recorded else ''}"
            )
            for module in self.filtered
        )
        if self.filtered:
            index = next((i for i, module in enumerate(self.filtered) if module.name == preferred), 0)
            options.highlighted = index
            self.show_module(self.filtered[index])
        else:
            self.show_module(None)

    def targets(self) -> list[Module]:
        if self.selected_names:
            return [module for module in self.modules if module.name in self.selected_names]
        return [self.selected] if self.selected is not None else []

    def show_module(self, module: Module | None) -> None:
        self.selected = module
        targets = self.targets()
        if not targets:
            details = "No matching modules. Change the filter or refresh discovery."
            documentation = ""
        elif len(targets) == 1:
            target = targets[0]
            shell = target.integration if target.has_shell else "not applicable"
            record = "recorded" if target.recorded else "unrecorded"
            details = (
                f"{target.name}{' (optional)' if target.optional else ''}\n"
                f"Install record: {record} | Shell integration: {shell}"
            )
            documentation = module_documentation(self.root, target)
        else:
            hidden = len(self.selected_names - {item.name for item in self.filtered})
            installs = sum(target.install_action == "install" for target in targets)
            enabled = sum(target.has_shell and target.integration == "enabled" for target in targets)
            disabled = sum(target.has_shell and target.integration == "disabled" for target in targets)
            no_shell = sum(not target.has_shell for target in targets)
            details = (
                f"{len(targets)} selected ({hidden} hidden by filter)\n"
                f"Next actions: {installs} install, {len(targets) - installs} upgrade\n"
                f"Shell integration: {enabled} enabled, {disabled} disabled, {no_shell} not applicable"
            )
            documentation = "**Selected modules:** " + ", ".join(f"`{target.name}`" for target in targets)
        self.screen_stack[0].query_one("#module-details", Static).update(Text(details))
        self.screen_stack[0].query_one("#module-documentation", Markdown).update(documentation)
        install_button = self.screen_stack[0].query_one("#install-upgrade", Button)
        install_button.label = targets[0].install_action.title() if len(targets) == 1 else "Install / Upgrade"
        shell_targets = [target for target in targets if target.has_shell]
        shell_states = {target.integration for target in shell_targets}
        toggle_button = self.screen_stack[0].query_one("#toggle-integration", Button)
        toggle_button.label = (
            {"enabled": "Disable", "disabled": "Enable"}.get(next(iter(shell_states)), "Toggle")
            if len(shell_states) == 1
            else "Toggle"
        )
        toggle_button.disabled = not shell_targets
        for action in ("install-upgrade", "uninstall"):
            self.screen_stack[0].query_one(f"#{action}", Button).disabled = not targets

    @on(Input.Changed, "#filter")
    def filter_changed(self, event: Input.Changed) -> None:
        self.filter_modules(self.selected.name if self.selected else None)

    @on(OptionList.OptionHighlighted, "#module-list")
    def module_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_index < len(self.filtered):
            self.show_module(self.filtered[event.option_index])

    @on(OptionList.OptionSelected, "#module-list")
    def module_toggled(self, event: OptionList.OptionSelected) -> None:
        if event.option_index >= len(self.filtered):
            return
        module = self.filtered[event.option_index]
        if module.name in self.selected_names:
            self.selected_names.remove(module.name)
        else:
            self.selected_names.add(module.name)
        self.filter_modules(module.name)

    @on(OptionList.OptionHighlighted, "#history-list")
    def history_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_index < len(self.history):
            self.show_result(self.history[event.option_index])

    @on(Button.Pressed)
    def operation_pressed(self, event: Button.Pressed) -> None:
        self.perform_action(event.button.id)

    def perform_action(self, action: str | None) -> None:
        if action == "clear-history":
            self.push_screen(
                ConfirmOperation(
                    f"Clear session history and permanently delete session-*.log and operation-*.log files in:\n{self.session.path.parent}\n\n"
                    "The current session log will be emptied and logging will continue. Close other manager sessions first. "
                    "This cannot be undone.",
                    "delete",
                ),
                self.confirm_clear_history,
            )
            return
        if action == "select-visible":
            self.selected_names.update(module.name for module in self.filtered)
            self.filter_modules(self.selected.name if self.selected else None)
            return
        if action == "clear-selection":
            self.selected_names.clear()
            self.filter_modules(self.selected.name if self.selected else None)
            return
        targets = self.targets()
        if not targets or action not in {"install-upgrade", "uninstall", "toggle-integration"}:
            return
        plan = plan_batch(self.root, targets, action, Path(__file__).resolve().parent)
        label = "apply" if action == "install-upgrade" else "toggle" if action == "toggle-integration" else action
        batch = Batch(self.root, plan, self.history.copy(), self.session)
        if not self.log_event(f"\nRequested operation: {action}\n{batch_description(plan)}\n"):
            return
        self.push_screen(
            ConfirmOperation(batch_description(plan), label, bool(plan.operations)),
            lambda confirmed: self.confirm_batch(confirmed, batch),
        )

    def confirm_clear_history(self, confirmed: bool) -> None:
        if not confirmed:
            return
        try:
            self.log_guard.clear(self.session)
        except OSError as exc:
            self.notify(f"Could not clear logs: {exc}. Some logs may have been deleted.", severity="error", timeout=12)
            return
        self.history.clear()
        options = self.query_one("#history-list", OptionList)
        options.clear_options()
        self.query_one("#result-summary", TextArea).text = "No operations in history."
        self.query_one("#highlights", TextArea).text = ""
        self.query_one("#output", TextArea).text = ""
        options.focus()
        self.notify("History and logs cleared.")

    def log_event(self, message: str) -> bool:
        try:
            self.session.write(message)
            return True
        except OSError as exc:
            self.query_one("#module-status", Static).update(
                Text(f"Could not write session log: {exc}. No new operation was started.")
            )
            return False

    def confirm_batch(self, confirmed: bool, batch: Batch) -> None:
        if not self.log_event(f"Confirmation: {'accepted' if confirmed else 'cancelled'}\n"):
            return
        if confirmed:
            self.call_after_refresh(self.perform_batch, batch)

    def perform_batch(self, batch: Batch) -> None:
        if batch.plan.handoff:
            self.exit(batch)
            return
        try:
            with self.suspend():
                results = run_batch(batch)
        except Exception as exc:  # noqa: BLE001 — Report failures and unrun batch targets.
            module, action = batch.plan.operations[0]
            self.log_event(f"\nCould not run batch: {traceback.format_exc()}\n")
            result = Result(module.name, action, datetime.now(), None, None, f"Could not run batch: {exc}", "")  # noqa: DTZ005 — Preserve local naive timestamps.
            result.unrun = tuple(f"{target.name} ({next_action})" for target, next_action in batch.plan.operations[1:])
            result.skipped = tuple(
                f"{target.name} ({next_action}): {reason}" for target, next_action, reason in batch.plan.skipped
            )
            results = [result]
        self.refresh_modules()
        for result in results:
            self.record_result(result)

    def record_result(self, result: Result) -> None:
        self.history.append(result)
        options = self.query_one("#history-list", OptionList)
        options.add_option(Text(f"{result.timestamp:%H:%M:%S} {result.module_name} {result.action}"))
        options.highlighted = len(self.history) - 1
        self.show_result(result)
        self.query_one("#views", TabbedContent).active = "history"
        self.call_after_refresh(self.query_one("#result-summary", TextArea).focus)

    def show_result(self, result: Result) -> None:
        self.query_one("#result-summary", TextArea).text = result.summary()
        self.query_one("#highlights", TextArea).text = result.highlights()
        self.query_one("#output", TextArea).text = result.output

    def action_show_help(self) -> None:
        self.push_screen(HelpScreen())

    def action_show_session_log(self) -> None:
        self.push_screen(SessionLogScreen(self.session.path))

    def action_press_button(self, button_id: str) -> None:
        if self.query_one("#views", TabbedContent).active == "modules":
            button = self.query_one(f"#{button_id}", Button)
            if not button.disabled:
                self.perform_action(button_id)

    def action_focus_pane(self, side: str) -> None:
        view = self.query_one("#views", TabbedContent).active
        target = (
            ("#module-list" if side == "left" else "#module-details-pane")
            if view == "modules"
            else ("#history-list" if side == "left" else "#output")
        )
        self.query_one(target).focus()

    def _handle_exception(self, error: Exception) -> None:
        try:
            self.session.write("\nUnhandled manager error:\n" + "".join(traceback.format_exception(error)))
        except OSError as log_error:
            print(f"Could not write session log: {log_error}", file=sys.stderr)
        super()._handle_exception(error)

    def action_search(self) -> None:
        self.query_one("#views", TabbedContent).active = "modules"
        self.call_after_refresh(self.query_one("#filter", Input).focus)

    def action_show_modules(self) -> None:
        self.query_one("#views", TabbedContent).active = "modules"
        self.call_after_refresh(self.query_one("#module-list", OptionList).focus)

    def action_show_history(self) -> None:
        self.query_one("#views", TabbedContent).active = "history"
        self.call_after_refresh(self.query_one("#history-list", OptionList).focus)

    def action_refresh_modules(self) -> None:
        self.refresh_modules()


def main() -> int:
    app = ModuleManager()
    try:
        batch = app.run()
        if batch is None:
            return app.return_code or 0
        if batch.prior_results:
            print("\nEarlier session history:", flush=True)
            for result in batch.prior_results:
                print(result.summary(), flush=True)
        print("\nThe manager has closed; starting the confirmed batch.\n", flush=True)
        results = run_batch(batch)
        if not results:
            return 1
        result = results[-1]
        return result.exit_code if result.exit_code is not None and not result.error and not result.read_error else 1
    except BaseException:
        app.session.write(f"\nManager error:\n{traceback.format_exc()}\n")
        raise
    finally:
        try:
            app.session.write(f"\nSession ended: {datetime.now().astimezone().isoformat(timespec='seconds')}\n")
            print(f"\nSession log: {app.session.path}", flush=True)
        finally:
            app.log_guard.close()


if __name__ == "__main__":
    sys.exit(main())
