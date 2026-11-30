export type MachineStatus = "online" | "offline" | "starting" | "error";
export type PowerAction = "shutdown" | "restart" | "sleep" | "lock";
export interface Machine {
  id: string;
  name: string;
  ip: string;
  mac: string;
  status: MachineStatus;
}
export const initialMachines: Machine[] = [
  {
    id: "studio",
    name: "Desktop Studio",
    ip: "192.168.1.104",
    mac: "A4:BB:6D:02:91:FC",
    status: "online",
  },
  {
    id: "office",
    name: "PC do escritório",
    ip: "192.168.1.108",
    mac: "B8:27:EB:45:11:AC",
    status: "offline",
  },
  {
    id: "server",
    name: "Home Server",
    ip: "192.168.1.120",
    mac: "DC:A6:32:85:EA:12",
    status: "online",
  },
];
export const statusLabels: Record<MachineStatus, string> = {
  online: "Online",
  offline: "Offline",
  starting: "Inicializando",
  error: "Indisponível",
};
export function needsConfirmation(action: PowerAction) {
  return action === "shutdown" || action === "restart";
}
export function statusAfterPower(action: PowerAction): MachineStatus {
  if (action === "restart") return "starting";
  if (action === "lock") return "online";
  return "offline";
}
export function validIp(ip: string) {
  const parts = ip.split(".");
  return parts.length === 4 && parts.every((p) => /^\d{1,3}$/.test(p) && Number(p) <= 255);
}
