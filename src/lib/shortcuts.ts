export interface Shortcut {
  key: string;
  ctrl?: boolean;
  shift?: boolean;
  alt?: boolean;
  handler: () => void;
}

function isEditableTarget(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false;
  const tag = target.tagName;
  return tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT" || target.isContentEditable;
}

/** F1-F24 never type text, so they stay shortcuts while a field or the editor has focus. */
function isFunctionKey(key: string): boolean {
  return /^F\d{1,2}$/.test(key);
}

/** Keys the web view answers with a page reload, which would drop the source and all UI state. */
export function isReloadKey(e: KeyboardEvent): boolean {
  return e.key === "F5" || ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "r");
}

export function registerShortcuts(shortcuts: Shortcut[]): () => void {
  function onKeyDown(e: KeyboardEvent) {
    if (isReloadKey(e) && (e.key === "F5" || !import.meta.env.DEV)) e.preventDefault();
    if (isEditableTarget(e.target) && !isFunctionKey(e.key)) return;

    for (const s of shortcuts) {
      const ctrl = e.ctrlKey || e.metaKey;
      if (
        e.key === s.key &&
        !!s.ctrl === ctrl &&
        !!s.shift === e.shiftKey &&
        !!s.alt === e.altKey
      ) {
        e.preventDefault();
        s.handler();
        return;
      }
    }
  }

  window.addEventListener("keydown", onKeyDown);
  return () => window.removeEventListener("keydown", onKeyDown);
}