// Yes/no questions before something gets lost. One dialog, mounted in App.
import { writable } from "svelte/store";

export interface ConfirmRequest {
  title: string;
  message: string;
  /** What is affected, one entry per line. */
  items?: string[];
  hint?: string;
  confirm: string;
  cancel: string;
}

interface OpenRequest extends ConfirmRequest {
  answer: (ok: boolean) => void;
}

export const confirmRequest = writable<OpenRequest | null>(null);

/** Resolves to true only if the user picks the confirming button. */
export function askConfirm(request: ConfirmRequest): Promise<boolean> {
  return new Promise((resolve) => {
    confirmRequest.update((open) => {
      open?.answer(false); // A newer question replaces an open one.
      return {
        ...request,
        answer: (ok) => {
          confirmRequest.set(null);
          resolve(ok);
        },
      };
    });
  });
}
