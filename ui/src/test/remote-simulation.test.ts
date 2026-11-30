import { describe, expect, it } from "vitest";
import { needsConfirmation, statusAfterPower, validIp } from "@/lib/remote-simulation";
describe("LAN power simulation", () => {
  it("requires confirmation before shutdown", () => {
    expect(needsConfirmation("shutdown")).toBe(true);
  });
  it("requires confirmation before restart", () => {
    expect(needsConfirmation("restart")).toBe(true);
  });
  it("restarting transitions into starting", () => {
    expect(statusAfterPower("restart")).toBe("starting");
  });
  it("shutdown leaves the machine offline", () => {
    expect(statusAfterPower("shutdown")).toBe("offline");
  });
  it("locking keeps the machine online", () => {
    expect(statusAfterPower("lock")).toBe("online");
  });
  it("accepts manual LAN IPv4 and rejects invalid octets", () => {
    expect(validIp("192.168.1.104")).toBe(true);
    expect(validIp("192.168.1.999")).toBe(false);
  });
});
