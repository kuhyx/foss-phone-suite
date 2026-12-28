package relay

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"slices"
	"strings"
	"testing"

	"go.mau.fi/mautrix-gmessages/pkg/libgm"
	"go.mau.fi/mautrix-gmessages/pkg/libgm/events"
)

const (
	cookies = `{"SID":"a","HSID":"b","OSID":"c","SSID":"d","APISID":"e","SAPISID":"f","__Secure-1PSIDTS":"g","NID":"h"}`
	token   = `{"token":"t","salt":"s"}`
)

type fakePairing struct {
	calls               []string
	config, start, stop error
	waits               bool
}

func (f *fakePairing) did(call string)                   { f.calls = append(f.calls, call) }
func (f *fakePairing) FetchConfig(context.Context) error { f.did("config"); return f.config }
func (f *fakePairing) Disconnect()                       { f.did("disconnect") }

func (f *fakePairing) StartGaiaPairing(_, _ context.Context, token *libgm.BotGuardToken) (string, *libgm.PairingSession, error) {
	f.did("start " + token.GetToken().GetSnapshot())
	return "🦊", &libgm.PairingSession{}, f.start
}

func (f *fakePairing) FinishGaiaPairing(ctx context.Context, _ *libgm.PairingSession) (string, error) {
	f.did("finish")
	if f.waits {
		<-ctx.Done()
		return "", fmt.Errorf("finish: %w", ctx.Err())
	}
	return "", f.stop
}

func (f *fakePairing) CancelGaiaPairing(context.Context, *libgm.PairingSession) error {
	f.did("cancel")
	return nil
}

func pairingWith(f *fakePairing) *Pairing { return &Pairing{auth: libgm.NewAuthData(), client: f} }

func TestPairing(t *testing.T) {
	f := &fakePairing{}
	p := pairingWith(f)
	if err := p.start(cookies, token); err != nil || p.Emoji() != "🦊" {
		t.Fatalf("emoji %q, error %v", p.Emoji(), err)
	}
	session, err := p.Finish()
	if err != nil {
		t.Fatal(err)
	}
	if want := []string{"config", "start t", "finish", "disconnect"}; !slices.Equal(f.calls, want) {
		t.Fatalf("calls %q, want %q", f.calls, want)
	}
	opened, err := Open(session, &heard{})
	if err != nil || len(opened.auth.Cookies) != 7 || opened.auth.Cookies["NID"] != "" {
		t.Fatalf("the link holds other cookies than it needs, or does not open: %v", err)
	}
}

func TestALoginHasToBeComplete(t *testing.T) {
	f := &fakePairing{}
	wantCode(t, pairingWith(f).start(`{"SID":"secret"}`, token), "failed")
	wantCode(t, pairingWith(f).start("", token), "failed")
	wantCode(t, pairingWith(f).start(cookies, `{"error":"timed out"}`), "failed")
	if f.calls != nil {
		t.Fatalf("asked Google without a login: %q", f.calls)
	}
}

func TestATryThatFailsSaysWhy(t *testing.T) {
	refused := events.HTTPError{Resp: &http.Response{StatusCode: http.StatusUnauthorized}}
	for name, test := range map[string]struct {
		fake fakePairing
		want string
	}{
		"no internet":     {fakePairing{config: errors.New("dial")}, "offline: "},
		"login refused":   {fakePairing{start: refused}, "failed: Google did not accept the login"},
		"other account":   {fakePairing{start: libgm.ErrNoDevicesFound}, "failed: Google knows no phone"},
		"silent phone":    {fakePairing{start: fmt.Errorf("%w (%w)", libgm.ErrPairingInitTimeout, libgm.ErrPhoneInactive)}, "failed: Google Messages does not answer"},
		"not a browser":   {fakePairing{start: events.ErrAttestationRequired}, "failed: Google did not accept this app"},
		"account may not": {fakePairing{start: events.ErrCallerNoPermission}, "failed: Google does not let"},
		"wrong emoji":     {fakePairing{stop: libgm.ErrIncorrectEmoji}, "failed: That was another emoji"},
		"nobody tapped":   {fakePairing{stop: libgm.ErrPairingTimeout}, "failed: Nobody tapped"},
	} {
		t.Run(name, func(t *testing.T) {
			p := pairingWith(&test.fake)
			err := p.start(cookies, token)
			if err == nil {
				_, err = p.Finish()
			}
			if err == nil || !strings.HasPrefix(err.Error(), test.want) {
				t.Errorf("error %v, want %q", err, test.want)
			}
			if test.fake.calls[len(test.fake.calls)-1] != "disconnect" {
				t.Errorf("stays connected: %q", test.fake.calls)
			}
		})
	}
}

func TestCancelEndsTheWaiting(t *testing.T) {
	f := &fakePairing{waits: true}
	p := pairingWith(f)
	if err := p.start(cookies, token); err != nil {
		t.Fatal(err)
	}
	p.Cancel()
	if _, err := p.Finish(); err == nil || !strings.Contains(err.Error(), "stopped") {
		t.Fatalf("error %v", err)
	}
	if !slices.Contains(f.calls, "cancel") {
		t.Fatalf("Google Messages still asks: %q", f.calls)
	}
}
