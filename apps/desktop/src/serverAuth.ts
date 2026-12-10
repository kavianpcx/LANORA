import { RequestError } from "./api.js";

export type ServerRoomMode = "direct" | "shared" | "legacy";

export type PlayerAuthMode = "password_required" | "passwordless" | "legacy_password";

export function playerJoinCredentials(
  mode: PlayerAuthMode,
  credential: string,
): { password?: string; code?: string } {
  if (mode === "password_required") return { password: credential };
  if (mode === "legacy_password") return { code: credential.trim() };
  return {};
}

type ApiRequest = <T>(server: string, path: string) => Promise<T>;

export async function discoverServerAccess(
  server: string,
  request: ApiRequest,
): Promise<{ roomMode: ServerRoomMode; playerAuth: PlayerAuthMode }> {
  try {
    const info = await request<{ playerAuth?: string; roomMode?: string }>(
      server,
      "/api/v1/connection-info",
    );
    if (info.roomMode === "direct" || info.roomMode === "shared") {
      if (info.playerAuth !== "passwordless") throw new RequestError("connection_info_invalid");
      return { roomMode: info.roomMode, playerAuth: "passwordless" };
    }
    if ((info.roomMode == null || info.roomMode === "legacy") &&
        (info.playerAuth === "password_required" || info.playerAuth === "passwordless")) {
      return { roomMode: "legacy", playerAuth: info.playerAuth };
    }
    throw new RequestError("connection_info_invalid");
  } catch (error) {
    if (error instanceof RequestError && error.status === 404) {
      // Alpha 0.2.0-alpha.4 and earlier require the old shared access code.
      return { roomMode: "legacy", playerAuth: "legacy_password" };
    }
    throw error;
  }
}

export async function discoverPlayerAuth(server: string, request: ApiRequest): Promise<PlayerAuthMode> {
  return (await discoverServerAccess(server, request)).playerAuth;
}
