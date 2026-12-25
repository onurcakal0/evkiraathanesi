export type Child = Node | string | null | undefined | false;

export function el<K extends keyof HTMLElementTagNameMap>(tag: K, props: Partial<Omit<HTMLElementTagNameMap[K], "style">> & { className?: string; key?: string } = {}, ...children: Child[]): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag), { key, ...rest } = props;
  Object.assign(node, rest);
  if (key) node.dataset.key = key;
  node.append(...children.filter((c): c is Node | string => Boolean(c)));
  return node;
}

const ICONS = {
  menu: "M4 6h16v2.4H4zM4 10.800h16v2.400H4zM4 15.600h16V18H4z",
  gear: "M19.4 13a7.6 7.6 0 0 0 0-2l2.1-1.6-2-3.5-2.5 1a7.4 7.4 0 0 0-1.7-1L15 3.3h-4l-.4 2.6a7.4 7.4 0 0 0-1.7 1l-2.5-1-2 3.5L6.600 11a7.600 7.600 0 0 0 0 2l-2.200 1.600 2 3.500 2.500-1a7.400 7.400 0 0 0 1.700 1l.4 2.600h4l.4-2.600a7.400 7.400 0 0 0 1.700-1l2.500 1 2-3.500zM13 15.500a3.500 3.500 0 1 1 0-7 3.500 3.500 0 0 1 0 7z",
  talk: "M4 4h16a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2h-8l-5 4.500V17H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zm3 5v2h10V9zm0 3.200v2h7v-2z",
  full: "M4 4h6v2.400H6.400V10H4zM14 4h6v6h-2.400V6.400H14zM4 14h2.400v3.600H10V20H4zM17.600 14H20v6h-6v-2.400h3.600z",
};

export function iconButton(icon: keyof typeof ICONS, label: string, onclick: () => void): HTMLButtonElement {
  const button = el("button", { className: "icon", title: label, onclick });
  button.setAttribute("aria-label", label);
  button.innerHTML = `<svg viewBox="0 0 24 24" aria-hidden="true"><path fill-rule="evenodd" d="${ICONS[icon]}"/></svg>`;
  return button;
}

/** Kahvehane markası: pirinç, ortası çay bardaklı. */
export const coin = (): HTMLElement => {
  const node = el("i", { className: "marka", ariaHidden: "true" });
  node.innerHTML = '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="11.500" fill="#e3b04a"/><circle cx="12" cy="12" r="9.300" fill="none" stroke="#6b400d" stroke-width="1.300"/><path fill="#5c330a" d="M8.500 6.500h7l-1.100 4.300 1.200 4.200h-7.200l1.200-4.200zM6.800 16h10.400v1.500H6.800z"/></svg>';
  return node;
};
export const amount = (n: number | string) => el("span", { className: "amount" }, coin(), String(n));
