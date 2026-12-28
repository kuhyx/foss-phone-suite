package relay

import (
	"context"

	"github.com/google/uuid"
	"go.mau.fi/mautrix-gmessages/pkg/libgm/gmproto"
	"google.golang.org/protobuf/proto"
)

// fetched is how many conversations and messages are searched for a match.
const fetched = 100

// Send hands a message to Google Messages, which sends it as RCS when the other
// side can receive that and as SMS or MMS otherwise. Google Messages stores it
// in Android's message database, and that is where its progress is read.
func (r *Relay) Send(to *People, message *Message) error {
	conversation, err := r.conversation(to, true)
	if err != nil {
		return err
	}
	ctx := context.Background()
	id := conversation.GetConversationID()
	var parts []*gmproto.MessageInfo
	for _, file := range message.files {
		media, err := r.client.UploadMedia(ctx, file.data, file.name, file.mime)
		if err != nil {
			return notSent(err)
		}
		parts = append(parts, &gmproto.MessageInfo{Data: &gmproto.MessageInfo_MediaContent{MediaContent: media}})
	}
	if message.Text != "" {
		parts = append(parts, &gmproto.MessageInfo{Data: &gmproto.MessageInfo_MessageContent{
			MessageContent: &gmproto.MessageContent{Content: message.Text},
		}})
	}
	if len(parts) == 0 {
		return failure(codeFailed, "There is nothing to send", nil)
	}
	tmpID := uuid.NewString()
	response, err := r.client.SendMessage(ctx, &gmproto.SendMessageRequest{
		ConversationID: id,
		MessagePayload: &gmproto.MessagePayload{
			TmpID:          tmpID,
			TmpID2:         tmpID,
			ConversationID: id,
			ParticipantID:  conversation.GetDefaultOutgoingID(),
			MessageInfo:    parts,
		},
		SIMPayload: sim(conversation),
		TmpID:      tmpID,
	})
	if err != nil {
		return afterSending(err)
	}
	switch response.GetStatus() {
	case gmproto.SendMessageResponse_SUCCESS:
		return nil
	case gmproto.SendMessageResponse_FAILURE_4:
		return failure(codeNotDefault, "Google Messages must be the default SMS app to send", nil)
	}
	return failure(codeFailed, "Google Messages refused the message", nil)
}

// MarkRead marks a whole conversation as read, for the other side too when
// read receipts are on. A conversation Google Messages does not have is fine.
func (r *Relay) MarkRead(with *People) error {
	conversation, err := r.conversation(with, false)
	if err != nil || conversation == nil {
		return err
	}
	err = r.client.MarkRead(context.Background(), conversation.GetConversationID(), conversation.GetLatestMessageID())
	if err != nil {
		return notSent(err)
	}
	return nil
}

// DeleteConversation deletes a conversation from the phone.
func (r *Relay) DeleteConversation(with *People) error {
	conversation, err := r.existing(with)
	if err != nil {
		return err
	}
	phone := ""
	if len(with.numbers) == 1 {
		phone = with.numbers[0]
	}
	if err := r.client.DeleteConversation(context.Background(), conversation.GetConversationID(), phone); err != nil {
		return notSent(err)
	}
	return nil
}

// DeleteMessage deletes the message with this date (in milliseconds) and text.
func (r *Relay) DeleteMessage(with *People, date int64, text string) error {
	conversation, err := r.existing(with)
	if err != nil {
		return err
	}
	ctx := context.Background()
	list, err := r.client.FetchMessages(ctx, conversation.GetConversationID(), fetched, nil)
	if err != nil {
		return notSent(err)
	}
	id := messageAt(list.GetMessages(), date, text)
	if id == "" {
		return failure(codeNotFound, "Google Messages does not have this message among the newest", nil)
	}
	response, err := r.client.DeleteMessage(ctx, id)
	if err != nil {
		return notSent(err)
	}
	if !response.GetSuccess() {
		return failure(codeFailed, "Google Messages refused to delete the message", nil)
	}
	return nil
}

func (r *Relay) existing(with *People) (*gmproto.Conversation, error) {
	conversation, err := r.conversation(with, false)
	if err == nil && conversation == nil {
		err = failure(codeNotFound, "Google Messages does not have this conversation", nil)
	}
	return conversation, err
}

// conversation finds the newest one with exactly these people. Without a match
// it is created, or nil when create is false.
func (r *Relay) conversation(with *People, create bool) (*gmproto.Conversation, error) {
	if len(with.numbers) == 0 {
		return nil, failure(codeFailed, "Nobody is chosen", nil)
	}
	if err := r.ready(); err != nil {
		return nil, err
	}
	ctx := context.Background()
	list, err := r.client.ListConversations(ctx, &gmproto.ListConversationsRequest{
		Count:  fetched,
		Folder: gmproto.ListConversationsRequest_INBOX,
	})
	if err != nil {
		return nil, notSent(err)
	}
	if found := withPeople(list.GetConversations(), with.numbers); found != nil || !create {
		return found, nil
	}
	request := &gmproto.GetOrCreateConversationRequest{}
	for _, number := range with.numbers {
		request.Numbers = append(request.Numbers, &gmproto.ContactNumber{
			MysteriousInt: 2, Number: number, Number2: number,
		})
	}
	made, err := r.client.GetOrCreateConversation(ctx, request)
	if err == nil && made.GetStatus() == gmproto.GetOrCreateConversationResponse_CREATE_RCS {
		// Everybody has RCS: Google Messages wants to hear that a group is meant.
		request.RCSGroupName = proto.String("")
		request.CreateRCSGroup = proto.Bool(true)
		made, err = r.client.GetOrCreateConversation(ctx, request)
	}
	if err != nil {
		return nil, notSent(err)
	}
	if made.GetConversation().GetConversationID() == "" {
		return nil, failure(codeFailed, "Google Messages could not start the conversation", nil)
	}
	return made.GetConversation(), nil
}
