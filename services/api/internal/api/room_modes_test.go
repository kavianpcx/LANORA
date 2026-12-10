package api

import (
	"io"
	"log/slog"
	"net/http"
	"strings"
	"testing"

	"lanora/services/api/internal/store"
)

func TestExplicitRoomModesPreserveLegacyPasswordAndIsolateNetwork(t *testing.T) {
	t.Setenv("LANORA_RELAY_PEER_URL", "tcp://relay.example.org:11010")
	t.Setenv("LANORA_ROOM_MODE", "legacy")
	legacy, db := testAPIWithDB(t)
	player1 := map[string]any{"deviceId": strings.Repeat("a", 32), "username": "First Player"}
	player2 := map[string]any{"deviceId": strings.Repeat("b", 32), "username": "Second Player"}
	secret := "LegacyTest9!Password"
	modeRequest(t, legacy, "PATCH", "/api/v1/admin/player-auth", "admin-test-token", map[string]string{
		"playerAuth": "password_required", "password": secret,
	}, 200)
	protectedPlayer := map[string]any{"deviceId": player1["deviceId"], "username": player1["username"], "password": secret}
	legacyJoin := modeRequest(t, legacy, "POST", "/api/v1/network/join", "", protectedPlayer, 200)
	legacyNet := legacyJoin["network"].(map[string]any)
	legacyToken := legacyJoin["accessToken"].(string)
	wantMode(t, legacy, "", "password_required")

	direct := handlerForRoomMode(t, db, "direct")
	wantMode(t, direct, "direct", "passwordless")
	directJoin := modeRequest(t, direct, "POST", "/api/v1/network/join", "", player1, 200)
	directNet := directJoin["network"].(map[string]any)
	directToken := directJoin["accessToken"].(string)
	otherJoin := modeRequest(t, direct, "POST", "/api/v1/network/join", "", player2, 200)
	if otherJoin["network"].(map[string]any)["networkSecret"] != directNet["networkSecret"] ||
		otherJoin["network"].(map[string]any)["networkName"] != directNet["networkName"] {
		t.Fatal("Direct participants did not receive the same network identity")
	}
	if len(otherJoin["members"].([]any)) != 2 {
		t.Fatal("Direct members missing from the room")
	}
	if directNet["networkSecret"] == legacyNet["networkSecret"] || directNet["networkName"] == legacyNet["networkName"] {
		t.Fatal("legacy and Direct network identities must be isolated")
	}
	modeRequest(t, direct, "GET", "/api/v1/network/config", legacyToken, nil, 401)
	modeRequest(t, direct, "GET", "/api/v1/network/config", directToken, nil, 200)
	modeRequest(t, direct, "POST", "/api/v1/network/heartbeat", directToken, map[string]string{"virtualIp": ""}, 200)
	modeRequest(t, direct, "PATCH", "/api/v1/network/profile", directToken, map[string]string{"username": "Direct Player", "avatar": "fox"}, 200)
	modeRequest(t, direct, "POST", "/api/v1/rooms", "", nil, 409)
	modeRequest(t, direct, "POST", "/api/v1/rooms/join", "", nil, 409)
	modeRequest(t, direct, "PATCH", "/api/v1/admin/player-auth", "admin-test-token", map[string]string{"playerAuth": "passwordless"}, 409)
	modeRequest(t, direct, "GET", "/api/v1/admin/player-auth", "", nil, 401)
	// Restarting Direct keeps its identity and active bearer without exposing the legacy one.
	restartedDirect := handlerForRoomMode(t, db, "direct")
	cfg := modeRequest(t, restartedDirect, "GET", "/api/v1/network/config", directToken, nil, 200)
	if cfg["networkSecret"] != directNet["networkSecret"] {
		t.Fatal("Direct identity changed on restart")
	}
	legacy = handlerForRoomMode(t, db, "legacy")
	wantMode(t, legacy, "", "password_required")
	modeRequest(t, legacy, "GET", "/api/v1/network/config", directToken, nil, 401)
	modeRequest(t, legacy, "GET", "/api/v1/network/config", legacyToken, nil, 200)
	modeRequest(t, legacy, "POST", "/api/v1/network/join", "", player1, 401)
	modeRequest(t, restartedDirect, "POST", "/api/v1/network/leave", directToken, nil, 200)
	modeRequest(t, restartedDirect, "GET", "/api/v1/network/config", directToken, nil, 401)
}

func TestSharedModePrivateInvitesOptionalPasswordAndRoomIsolation(t *testing.T) {
	t.Setenv("LANORA_RELAY_PEER_URL", "tcp://relay.example.org:11010")
	t.Setenv("LANORA_ROOM_MODE", "shared")
	h, db := testAPIWithDB(t)
	wantMode(t, h, "shared", "passwordless")
	modeRequest(t, h, "POST", "/api/v1/network/join", "", nil, 409)
	modeRequest(t, h, "GET", "/api/v1/network/config", "", nil, 409)
	modeRequest(t, h, "PATCH", "/api/v1/admin/player-auth", "admin-test-token", map[string]string{"playerAuth": "passwordless"}, 409)
	const password = "RoomPassword9!Fixture"
	created := modeRequest(t, h, "POST", "/api/v1/rooms", "", map[string]any{
		"name": "Protected Room", "username": "Host Player", "password": password,
		"visibility": "public", "requireApproval": true,
	}, 201)
	roomA := created["roomId"].(string)
	hostToken := created["accessToken"].(string)
	secretFieldsAbsent(t, created["room"].(map[string]any))
	if created["room"].(map[string]any)["visibility"] != "private" || created["room"].(map[string]any)["requireApproval"] != false {
		t.Fatal("Shared room did not enforce private code-only, immediate-join policy")
	}
	list := modeRequest(t, h, "GET", "/api/v1/rooms", "", nil, 200)
	if len(list["rooms"].([]any)) != 0 {
		t.Fatal("Shared rooms must not be discoverable without their code")
	}
	modeRequest(t, h, "POST", "/api/v1/rooms/join", "", map[string]any{"username": "Guest Player", "roomId": roomA, "password": password}, 400)
	modeRequest(t, h, "POST", "/api/v1/rooms/join", "", map[string]any{"username": "Guest Player", "inviteCode": "ABCDEF123456"}, 404)
	try := map[string]any{"username": "Guest Player", "inviteCode": strings.ToLower(created["inviteCode"].(string))}
	noPassword := modeRequest(t, h, "POST", "/api/v1/rooms/join", "", try, 401)
	try["password"] = "Incorrect"
	badPassword := modeRequest(t, h, "POST", "/api/v1/rooms/join", "", try, 401)
	for _, response := range []map[string]any{noPassword, badPassword} {
		if response["error"].(map[string]any)["code"] != "invalid_password" {
			t.Fatal("Expected the same password-required error for missing and wrong credentials")
		}
		secretFieldsAbsent(t, response)
	}
	try["password"] = password
	member := modeRequest(t, h, "POST", "/api/v1/rooms/join", "", try, 200)
	if member["status"] != "approved" || member["roomId"] != roomA {
		t.Fatal("Joining the protected room did not immediately authorize the guest")
	}
	guestToken := member["accessToken"].(string)
	secretFieldsAbsent(t, modeRequest(t, h, "GET", "/api/v1/rooms/"+roomA, guestToken, nil, 200))
	secretFieldsAbsent(t, modeRequest(t, h, "GET", "/api/v1/rooms/"+roomA+"/membership", guestToken, nil, 200))
	aHost := modeRequest(t, h, "GET", "/api/v1/rooms/"+roomA+"/network", hostToken, nil, 200)
	aGuest := modeRequest(t, h, "GET", "/api/v1/rooms/"+roomA+"/network", guestToken, nil, 200)
	if aHost["networkSecret"] != aGuest["networkSecret"] || aHost["networkName"] != aGuest["networkName"] {
		t.Fatal("Authorized members of the same room must share its network identity")
	}
	openRoom := modeRequest(t, h, "POST", "/api/v1/rooms", "", map[string]any{"name": "Open Room", "username": "Other Host"}, 201)
	roomB := openRoom["roomId"].(string)
	openJoin := modeRequest(t, h, "POST", "/api/v1/rooms/join", "", map[string]any{"username": "Open Guest", "inviteCode": openRoom["inviteCode"]}, 200)
	bGuest := modeRequest(t, h, "GET", "/api/v1/rooms/"+roomB+"/network", openJoin["accessToken"].(string), nil, 200)
	if aGuest["networkSecret"] == bGuest["networkSecret"] || aGuest["networkName"] == bGuest["networkName"] {
		t.Fatal("Different rooms must have distinct EasyTier identities and secrets")
	}
	for _, request := range []struct {
		path, token string
		status      int
	}{
		{"/api/v1/rooms/" + roomB + "/network", guestToken, 403},
		{"/api/v1/rooms/" + roomA + "/network", "", 401},
		{"/api/v1/rooms/" + roomA + "/network", created["inviteCode"].(string), 401},
		{"/api/v1/rooms/" + roomA, openJoin["accessToken"].(string), 403},
	} {
		secretFieldsAbsent(t, modeRequest(t, h, "GET", request.path, request.token, nil, request.status))
	}
	var stored string
	if err := db.QueryRow("SELECT password_hash FROM rooms WHERE id=?", roomA).Scan(&stored); err != nil ||
		strings.Contains(stored, password) || !strings.HasPrefix(stored, "pbkdf2-sha256$") {
		t.Fatal("protected room password was not stored as a hash")
	}
	legacy := handlerForRoomMode(t, db, "legacy")
	modeRequest(t, legacy, "GET", "/api/v1/rooms/"+roomA+"/network", hostToken, nil, 401)
	modeRequest(t, legacy, "POST", "/api/v1/rooms/join", "", try, 404)
	h = handlerForRoomMode(t, db, "shared")
	modeRequest(t, h, "GET", "/api/v1/rooms/"+roomA+"/network", guestToken, nil, 200)
	modeRequest(t, h, "POST", "/api/v1/rooms/"+roomA+"/leave", guestToken, nil, 200)
	modeRequest(t, h, "GET", "/api/v1/rooms/"+roomA+"/network", guestToken, nil, 401)
	modeRequest(t, h, "DELETE", "/api/v1/rooms/"+roomA, hostToken, nil, 200)
	modeRequest(t, h, "POST", "/api/v1/rooms/join", "", try, 404)
}

func TestSharedHostCanChangeOrRemovePasswordForFutureJoins(t *testing.T) {
	t.Setenv("LANORA_RELAY_PEER_URL", "tcp://relay.example.org:11010")
	t.Setenv("LANORA_ROOM_MODE", "shared")
	h := testAPI(t)
	created := modeRequest(t, h, "POST", "/api/v1/rooms", "", map[string]any{"name": "Room Policy", "username": "Host Player"}, 201)
	roomA := "/api/v1/rooms/" + created["roomId"].(string)
	hostToken := created["accessToken"].(string)
	if created["room"].(map[string]any)["hasPassword"] != false {
		t.Fatal("New passwordless room advertised a password")
	}
	join := map[string]any{"username": "Guest Player", "inviteCode": created["inviteCode"]}
	member := modeRequest(t, h, "POST", "/api/v1/rooms/join", "", join, 200)
	memberToken := member["accessToken"].(string)
	before := modeRequest(t, h, "GET", roomA+"/network", memberToken, nil, 200)
	other := modeRequest(t, h, "POST", "/api/v1/rooms", "", map[string]any{"name": "Unrelated Room", "username": "Other Host"}, 201)
	newPassword := map[string]string{"password": " Password is literal 9! "}
	modeRequest(t, h, "PATCH", roomA+"/password", "", newPassword, 401)
	modeRequest(t, h, "PATCH", roomA+"/password", memberToken, newPassword, 403)
	modeRequest(t, h, "PATCH", roomA+"/password", other["accessToken"].(string), newPassword, 403)
	modeRequest(t, h, "PATCH", roomA+"/password", hostToken, map[string]string{}, 400)
	modeRequest(t, h, "PATCH", roomA+"/password", hostToken, map[string]string{"password": strings.Repeat("ب", 65)}, 400)
	changed := modeRequest(t, h, "PATCH", roomA+"/password", hostToken, newPassword, 200)
	secretFieldsAbsent(t, changed)
	if changed["hasPassword"] != true {
		t.Fatal("Room did not report enabled password")
	}
	current := modeRequest(t, h, "GET", roomA, memberToken, nil, 200)
	secretFieldsAbsent(t, current)
	if current["hasPassword"] != true {
		t.Fatal("Room metadata did not reflect the password change")
	}
	after := modeRequest(t, h, "GET", roomA+"/network", memberToken, nil, 200)
	if before["networkSecret"] != after["networkSecret"] {
		t.Fatal("Changing future join policy broke an existing authorized member")
	}
	modeRequest(t, h, "POST", "/api/v1/rooms/join", "", join, 401)
	join["password"] = strings.TrimSpace(newPassword["password"])
	modeRequest(t, h, "POST", "/api/v1/rooms/join", "", join, 401)
	join["password"] = newPassword["password"]
	modeRequest(t, h, "POST", "/api/v1/rooms/join", "", join, 200)
	removed := modeRequest(t, h, "PATCH", roomA+"/password", hostToken, map[string]string{"password": ""}, 200)
	secretFieldsAbsent(t, removed)
	if removed["hasPassword"] != false {
		t.Fatal("Room did not report removed password")
	}
	delete(join, "password")
	modeRequest(t, h, "POST", "/api/v1/rooms/join", "", join, 200)
}

func TestUnknownRoomModeNeverFallsBackToOpenAccess(t *testing.T) {
	if ValidateRoomMode("shraed") == nil {
		t.Fatal("unsupported mode should fail process startup")
	}
	t.Setenv("LANORA_ROOM_MODE", "shraed")
	h := testAPI(t)
	modeRequest(t, h, "GET", "/api/v1/connection-info", "", nil, 503)
	modeRequest(t, h, "POST", "/api/v1/network/join", "", nil, 503)
}

func handlerForRoomMode(t *testing.T, db *store.DB, mode string) http.Handler {
	t.Helper()
	t.Setenv("LANORA_ROOM_MODE", mode)
	return New(db, slog.New(slog.NewTextHandler(io.Discard, nil)), "admin-test-token")
}

func modeRequest(t *testing.T, h http.Handler, method, path, token string, body any, want int) map[string]any {
	t.Helper()
	status, result := call(t, h, method, path, token, body)
	if status != want {
		t.Fatalf("%s %s: got status %d, want %d", method, path, status, want)
	}
	return result
}

func wantMode(t *testing.T, h http.Handler, expectedMode, expectedPolicy string) {
	t.Helper()
	result := modeRequest(t, h, "GET", "/api/v1/connection-info", "", nil, 200)
	actualMode, _ := result["roomMode"].(string)
	if actualMode != expectedMode || result["playerAuth"] != expectedPolicy {
		t.Fatal("server discovery did not expose the expected mode/policy")
	}
	secretFieldsAbsent(t, result)
}

func secretFieldsAbsent(t *testing.T, result map[string]any) {
	t.Helper()
	for _, key := range []string{"password", "passwordHash", "inviteCode", "inviteHash", "accessToken", "networkSecret", "adminToken", "code", "network"} {
		if _, exists := result[key]; exists {
			t.Fatalf("Unexpected credential field %q", key)
		}
	}
}
