package relay

import (
	"strings"

	"go.mau.fi/mautrix-gmessages/pkg/libgm/gmproto"
)

// key makes the ways of writing one number equal: "+48 600 100 200" and
// "600100200". Names such as "InPost" stay names.
func key(number string) string {
	digits := strings.Map(func(char rune) rune {
		if char >= '0' && char <= '9' {
			return char
		}
		return -1
	}, number)
	if strings.Trim(number, "+0123456789 -()./") != "" {
		return strings.ToLower(strings.TrimSpace(number))
	}
	if len(digits) > 9 {
		return digits[len(digits)-9:]
	}
	return digits
}

func withPeople(conversations []*gmproto.Conversation, numbers []string) *gmproto.Conversation {
	wanted := map[string]bool{}
	for _, number := range numbers {
		wanted[key(number)] = true
	}
	var newest *gmproto.Conversation
	for _, conversation := range conversations {
		if !hasExactly(conversation, wanted) {
			continue
		}
		if newest == nil || conversation.GetLastMessageTimestamp() > newest.GetLastMessageTimestamp() {
			newest = conversation
		}
	}
	return newest
}

func hasExactly(conversation *gmproto.Conversation, wanted map[string]bool) bool {
	found := map[string]bool{}
	for _, person := range conversation.GetParticipants() {
		if person.GetIsMe() || !person.GetIsVisible() {
			continue
		}
		number := key(person.GetID().GetNumber())
		if !wanted[number] {
			return false
		}
		found[number] = true
	}
	return len(found) == len(wanted)
}

// messageAt finds a message by what Android's database knows of it. MMS and
// RCS rows are dated in whole seconds there, Google Messages counts in µs.
func messageAt(messages []*gmproto.Message, date int64, text string) string {
	best, id := int64(1000), ""
	for _, message := range messages {
		off := message.GetTimestamp()/1000 - date
		if off < 0 {
			off = -off
		}
		if off < best && textOf(message) == text {
			best, id = off, message.GetMessageID()
		}
	}
	return id
}

func textOf(message *gmproto.Message) string {
	var texts []string
	for _, part := range message.GetMessageInfo() {
		if content := part.GetMessageContent(); content != nil {
			texts = append(texts, content.GetContent())
		}
	}
	return strings.Join(texts, "\n")
}

func sim(conversation *gmproto.Conversation) *gmproto.SIMPayload {
	for _, person := range conversation.GetParticipants() {
		if person.GetIsMe() && person.GetID().GetParticipantID() == conversation.GetDefaultOutgoingID() && person.GetSimPayload() != nil {
			return person.GetSimPayload()
		}
	}
	return conversation.GetSimCard().GetSIMData().GetSIMPayload()
}
