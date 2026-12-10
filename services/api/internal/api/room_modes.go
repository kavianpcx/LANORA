package api

import (
	"fmt"
	"net/http"
	"strings"
)

type roomMode string

const (
	modeLegacy roomMode = "legacy"
	modeDirect roomMode = "direct"
	modeShared roomMode = "shared"
)

func parseRoomMode(value string) (roomMode, error) {
	switch strings.TrimSpace(value) {
	case "", "legacy":
		return modeLegacy, nil
	case "direct":
		return modeDirect, nil
	case "shared":
		return modeShared, nil
	default:
		return "", fmt.Errorf("LANORA_ROOM_MODE must be direct, shared, or legacy")
	}
}

// ValidateRoomMode is called before the server opens its database or listener.
func ValidateRoomMode(value string) error {
	_, err := parseRoomMode(value)
	return err
}

func (a *API) modeRoutes(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		path := r.URL.Path
		if (a.roomMode == modeShared && strings.HasPrefix(path, "/api/v1/network/")) ||
			(a.roomMode == modeDirect && (path == "/api/v1/rooms" || strings.HasPrefix(path, "/api/v1/rooms/") || path == "/api/v1/events")) {
			writeErr(w, http.StatusConflict, "server_mode_conflict", "This operation is unavailable in the server's selected mode")
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (a *API) networkMembersTable() string {
	// This identifier is selected by compile-time constants, never by request data.
	if a.roomMode == modeDirect {
		return "direct_members"
	}
	return "shared_members"
}

func (a *API) configureDirectNetwork() {
	id, err := randomHex(16)
	if err != nil {
		a.log.Error("direct network initialization failed", "error_type", "random")
		return
	}
	secret, err := randomHex(32)
	if err != nil {
		a.log.Error("direct network initialization failed", "error_type", "random")
		return
	}
	_, err = a.db.Exec("INSERT INTO direct_network(id, network_name, network_secret) VALUES(1, ?, ?) ON CONFLICT(id) DO NOTHING", "lanora-"+id, secret)
	if err != nil {
		a.log.Error("direct network initialization failed", "error_type", "database")
	}
}

func (a *API) loadPlayerNetwork() (sharedNetworkState, error) {
	if a.roomMode != modeDirect {
		return a.loadSharedNetwork()
	}
	state := sharedNetworkState{PlayerAuth: "passwordless"}
	err := a.db.QueryRow("SELECT network_name, network_secret FROM direct_network WHERE id=1").Scan(&state.Name, &state.Secret)
	return state, err
}

// Changing a room password limits future joins only. Existing approved
// memberships and EasyTier credentials are unaffected; host moderation has
// separate revoke-and-rotate operations.
func (a *API) updateRoomPassword(w http.ResponseWriter, r *http.Request) {
	if a.roomMode != modeShared {
		writeErr(w, http.StatusConflict, "server_mode_conflict", "Room password changes are available only in Shared mode")
		return
	}
	p, ok := a.authenticate(w, r)
	if !ok {
		return
	}
	id := r.PathValue("id")
	if p.RoomID != id || p.Role != "host" {
		writeErr(w, http.StatusForbidden, "host_required", "Only the room host may change its password")
		return
	}
	var in struct {
		Password *string `json:"password"`
	}
	if !decode(w, r, &in) {
		return
	}
	if in.Password == nil || len(*in.Password) > 128 {
		writeErr(w, http.StatusBadRequest, "invalid_input", "Specify a password up to 128 bytes, or use an empty string to remove it")
		return
	}
	hashValue, err := makePasswordHash(*in.Password)
	if err != nil {
		serverError(w, err)
		return
	}
	a.joinMu.Lock()
	defer a.joinMu.Unlock()
	res, err := a.db.Exec("UPDATE rooms SET password_hash=? WHERE id=? AND host_id=? AND room_mode=?", hashValue, id, p.UserID, modeShared)
	if err != nil {
		serverError(w, err)
		return
	}
	count, err := res.RowsAffected()
	if err != nil {
		serverError(w, err)
		return
	}
	if count != 1 {
		writeErr(w, http.StatusNotFound, "room_not_found", "The room no longer exists")
		return
	}
	hasPassword := hashValue != ""
	a.publish(id, "room.password_policy", map[string]bool{"hasPassword": hasPassword})
	writeJSON(w, http.StatusOK, map[string]bool{"hasPassword": hasPassword})
}
