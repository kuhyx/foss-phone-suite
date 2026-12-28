package relay

import (
	"context"
	"encoding/json"
	"errors"
	"slices"
	"time"

	"github.com/rs/zerolog"
	"go.mau.fi/mautrix-gmessages/pkg/libgm"
	"go.mau.fi/mautrix-gmessages/pkg/libgm/events"
	"go.mau.fi/util/exhttp"
)

// tapTime is how long the user has for the emoji.
const tapTime = 5 * time.Minute

// Script runs on messages.google.com once the user has signed in there. Its
// promise gives an object whose botguard_token Pair takes.
func Script() string { return libgm.BotGuardExtractJS }

// login reads cookies, a JSON object of names and values, and keeps only those
// that Google Messages needs.
func login(cookies string) (map[string]string, error) {
	var all map[string]string
	if json.Unmarshal([]byte(cookies), &all) != nil {
		// The cause could quote a cookie: it stays out of the log.
		return nil, failure(codeFailed, "The Google login cannot be read. Sign in again", nil)
	}
	for _, name := range libgm.RequiredCookies {
		if all[name] == "" {
			return nil, failure(codeFailed, "The Google login is not complete. Sign in again", nil)
		}
	}
	for name := range all {
		if !slices.Contains(libgm.RequiredCookies, name) && name != "__Secure-1PSIDTS" {
			delete(all, name)
		}
	}
	return all, nil
}

// pairingClient is the part of libgm.Client that a pairing uses.
type pairingClient interface {
	FetchConfig(ctx context.Context) error
	StartGaiaPairing(ctx, background context.Context, token *libgm.BotGuardToken) (string, *libgm.PairingSession, error)
	FinishGaiaPairing(ctx context.Context, pending *libgm.PairingSession) (string, error)
	CancelGaiaPairing(ctx context.Context, pending *libgm.PairingSession) error
	Disconnect()
}

// Pairing is one try to be accepted by Google Messages. It has a client of its
// own, as the library takes one that got halfway for a paired one.
type Pairing struct {
	auth    *libgm.AuthData
	client  pairingClient
	pending *libgm.PairingSession
	emoji   string
	ctx     context.Context
	cancel  context.CancelFunc
}

// Pair asks Google Messages to accept this app. Cookies are the Google login,
// a JSON object of names and values, and token is what Script gave.
func Pair(cookies, token string) (*Pairing, error) {
	auth := libgm.NewAuthData()
	made := &Pairing{auth: auth, client: libgm.NewClient(auth, nil, zerolog.Nop(), exhttp.SensibleClientSettings)}
	if err := made.start(cookies, token); err != nil {
		return nil, err
	}
	return made, nil
}

func (p *Pairing) start(cookies, token string) error {
	found, err := login(cookies)
	if err != nil {
		return err
	}
	proof, err := libgm.ParseBotGuardToken(token)
	if err != nil {
		return failure(codeFailed, "Google's page did not answer as expected. Try again", err)
	}
	p.auth.SetCookies(found)
	p.ctx, p.cancel = context.WithTimeout(context.Background(), tapTime)
	if err = p.client.FetchConfig(p.ctx); err == nil {
		p.emoji, p.pending, err = p.client.StartGaiaPairing(p.ctx, p.ctx, proof)
	}
	if err != nil {
		p.end()
		return notPaired(err)
	}
	return nil
}

// Emoji is the one to tap in Google Messages.
func (p *Pairing) Emoji() string { return p.emoji }

// Finish waits until the user has tapped the emoji. It returns the session for
// Open.
func (p *Pairing) Finish() (string, error) {
	defer p.end()
	if _, err := p.client.FinishGaiaPairing(p.ctx, p.pending); err != nil {
		// Google Messages may still show the emojis.
		_ = p.client.CancelGaiaPairing(context.Background(), p.pending)
		if errors.Is(p.ctx.Err(), context.DeadlineExceeded) {
			err = libgm.ErrPairingTimeout
		}
		return "", notPaired(err)
	}
	session, err := json.Marshal(p.auth)
	if err != nil {
		return "", failure(codeFailed, "The link cannot be stored", err)
	}
	return string(session), nil
}

// Cancel ends the waiting of Finish with an error.
func (p *Pairing) Cancel() { p.cancel() }

func (p *Pairing) end() {
	p.cancel()
	p.client.Disconnect()
}

// notPaired words an error of a pairing.
func notPaired(err error) error {
	const account = "Google knows no phone with this account. Sign in with the one that Google Messages shows under Device pairing"
	for _, known := range []struct {
		cause error
		text  string
	}{
		{context.Canceled, "The linking was stopped"},
		{libgm.ErrPairingTimeout, "Nobody tapped the emoji in time. Try again"},
		{libgm.ErrIncorrectEmoji, "That was another emoji. Try again"},
		{libgm.ErrPairingCancelled, "Google Messages was told not to link. Try again"},
		{libgm.ErrPairingSuperseded, "A newer try replaced this one. Try again"},
		{libgm.ErrNoDevicesFound, account},
		{libgm.ErrPhoneNotFound, account},
		{libgm.ErrPairingInitTimeout, "Google Messages does not answer. Open it, wait until RCS chats are on and try again"},
		// Before the next one, which it resembles.
		{events.ErrAttestationRequired, "Google did not accept this app as a browser. Try again later"},
		{events.ErrCallerNoPermission, "Google does not let this account link. Try another one"},
	} {
		if errors.Is(err, known.cause) {
			return failure(codeFailed, known.text, err)
		}
	}
	if isUnpaired(err) {
		return failure(codeFailed, "Google did not accept the login. Sign in again", err)
	}
	return notSent(err)
}
