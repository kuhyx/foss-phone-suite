package relay

import (
	"errors"
	"fmt"
	"log"
	"net"
	"net/http"

	"go.mau.fi/mautrix-gmessages/pkg/libgm"
	"go.mau.fi/mautrix-gmessages/pkg/libgm/events"
)

// Every error the relay returns reads "code: sentence". With each code but
// maybe_sent it is certain that nothing was sent.
const (
	codeOffline    = "offline"
	codeUnpaired   = "unpaired"
	codeNotDefault = "not_default"
	codeMaybeSent  = "maybe_sent"
	codeNotFound   = "not_found"
	codeFailed     = "failed"
)

type relayError struct {
	code, text string
	cause      error
}

// Error leaves the cause to Android's log: users can do nothing with it.
func (e *relayError) Error() string {
	return fmt.Sprintf("%s: %s.", e.code, e.text)
}

func (e *relayError) Unwrap() error { return e.cause }

func failure(code, text string, cause error) error {
	if cause != nil {
		log.Printf("relay: %s: %v", code, cause)
	}
	return &relayError{code: code, text: text, cause: cause}
}

func isUnpaired(err error) bool {
	var http4xx events.HTTPError
	return errors.Is(err, libgm.ErrPairingPermissionDenied) ||
		errors.Is(err, libgm.ErrPairingKeysRejected) ||
		errors.Is(err, events.ErrInvalidCredentials) ||
		errors.Is(err, events.ErrRequestedEntityNotFound) ||
		errors.As(err, &http4xx) && http4xx.Resp != nil &&
			(http4xx.Resp.StatusCode == http.StatusUnauthorized || http4xx.Resp.StatusCode == http.StatusForbidden)
}

func unanswered(err error) bool {
	return errors.Is(err, libgm.ErrPhoneNotResponding) ||
		errors.Is(err, libgm.ErrNoServerResponse) ||
		errors.Is(err, libgm.ErrConnectionClosed)
}

// notSent words an error of a step that comes before the sending.
func notSent(err error) error {
	var known *relayError
	switch {
	case errors.As(err, &known):
		return err
	case isUnpaired(err):
		return failure(codeUnpaired, "Google Messages ended the link. Link it again", err)
	case unanswered(err):
		return failure(codeOffline, "Google Messages does not answer. Open it once and try again", err)
	}
	var network net.Error
	if errors.As(err, &network) {
		return failure(codeOffline, "Google Messages cannot be reached. Check the internet connection", err)
	}
	return failure(codeOffline, fmt.Sprintf("Google Messages cannot be reached (%s)", err), err)
}

// afterSending words an error of the sending itself. The message may be on its
// way unless Google's server turned the request down.
func afterSending(err error) error {
	var answer events.HTTPError
	broken := errors.As(err, &answer) && answer.Resp != nil && answer.Resp.StatusCode >= http.StatusInternalServerError
	if unanswered(err) || broken || errors.Is(err, libgm.ErrResponseWasAccountChange) {
		return failure(codeMaybeSent, "Google Messages did not confirm the message. Look whether it is in the conversation before you send it again", err)
	}
	return notSent(err)
}
