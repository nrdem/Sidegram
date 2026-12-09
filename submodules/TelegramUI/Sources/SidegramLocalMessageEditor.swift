import Foundation
import Postbox
import AccountContext
import ChatInterfaceState
import ChatPresentationInterfaceState
import TelegramCore
import TextFormat

extension ChatControllerImpl {
    func openSidegramLocalEditor(message: EngineRawMessage) {
        let accountId = self.context.account.peerId.toInt64()
        let currentText = SidegramLocalMessageText.get(message.id, accountPeerId: accountId)
        let entities = currentText == nil ? (message.textEntitiesAttribute?.entities ?? []) : SidegramLocalMessageText.entities(message.id, accountPeerId: accountId)
        let text = chatInputStateStringWithAppliedEntities(currentText ?? message.text, entities: entities)
        let media = SidegramLocalMessageText.media(message.id, accountPeerId: accountId)
        self.updateChatPresentationInterfaceState(animated: true, interactive: true, { state in
            var state = state.updatedInterfaceState {
                $0.withoutSelectionState().withUpdatedEditMessage(ChatEditMessageState(
                    messageId: message.id,
                    inputState: ChatTextInputState(inputText: text),
                    disableUrlPreviews: [],
                    inputTextMaxLength: 4096,
                    mediaCaptionIsAbove: nil
                ))
            }
            state = state.updatedEditMessageState(ChatEditInterfaceMessageState(content: .media(mediaOptions: [.imageOrVideo, .file]), mediaReference: media, isLocal: true))
            state = state.updatedEditingUrlPreview(nil).updatedSearch(nil).updatedInputMode({ _ in .text }).updatedShowCommands(false)
            return state
        })
        if !self.chatDisplayNode.ensureInputViewFocused() {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.presentationInterfaceState.editMessageState?.isLocal == true else { return }
                self.chatDisplayNode.ensureInputViewFocused()
            }
        }
    }

    func applySidegramLocalEdit(_ edit: ChatEditMessageState, media: AnyMediaReference?) {
        guard self.presentationInterfaceState.editMessageState?.isLocal == true,
              self.presentationInterfaceState.interfaceState.editMessage?.messageId == edit.messageId else {
            return
        }
        let accountId = self.context.account.peerId.toInt64()
        let text = trimChatInputText(convertMarkdownToAttributes(expandedInputStateAttributedString(edit.inputState.inputText)))
        if text.string.isEmpty, media == nil,
           self.chatDisplayNode.historyNode.messageInCurrentHistoryView(edit.messageId)?.media.isEmpty != false {
            return
        }

        let entities = generateTextEntities(text.string, enabledTypes: .all, currentEntities: generateChatInputTextEntities(text))
        SidegramLocalMessageText.set(text.string, id: edit.messageId, accountPeerId: accountId)
        SidegramLocalMessageText.setEntities(entities, id: edit.messageId, accountPeerId: accountId)
        if let media {
            SidegramLocalMessageText.setMedia(self.retainSidegramLocalMedia(media, for: edit.messageId), id: edit.messageId, accountPeerId: accountId)
        }

        self.updateChatPresentationInterfaceState(animated: true, interactive: true, { state in
            return state.updatedInterfaceState { $0.withUpdatedEditMessage(nil) }.updatedEditMessageState(nil)
        })
        self.chatDisplayNode.historyNode.requestMessageUpdate(edit.messageId)
    }

    private func retainSidegramLocalMedia(_ reference: AnyMediaReference, for messageId: MessageId) -> AnyMediaReference {
        let directory = SidegramLocalMessageText.photoURL(messageId, accountPeerId: self.context.account.peerId.toInt64()).deletingLastPathComponent()
        func copyLocalResource(_ resource: TelegramMediaResource) -> LocalFileReferenceMediaResource? {
            guard resource is LocalFileReferenceMediaResource || resource is LocalFileMediaResource else {
                return nil
            }
            let sourcePath = self.context.account.postbox.mediaBox.completedResourcePath(resource)
                ?? (resource as? LocalFileReferenceMediaResource)?.localFilePath
            guard let sourcePath else { return nil }
            let source = URL(fileURLWithPath: sourcePath)
            guard source.deletingLastPathComponent() != directory else { return nil }
            let id = Int64.random(in: 1 ... Int64.max)
            let destination = directory.appendingPathComponent("attachment-\(id)")
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: source, to: destination)
                let size = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init)
                return LocalFileReferenceMediaResource(localFilePath: destination.path, randomId: id, size: size)
            } catch {
                return nil
            }
        }

        if let file = reference.media as? TelegramMediaFile, let resource = copyLocalResource(file.resource) {
            return .standalone(media: file.withUpdatedResource(resource))
        }
        if let image = reference.media as? TelegramMediaImage,
           let representation = image.representations.last, let resource = copyLocalResource(representation.resource) {
            let localRepresentation = TelegramMediaImageRepresentation(
                dimensions: representation.dimensions, resource: resource, progressiveSizes: [],
                immediateThumbnailData: representation.immediateThumbnailData, hasVideo: false, isPersonal: false
            )
            return .standalone(media: TelegramMediaImage(
                imageId: image.imageId, representations: [localRepresentation], immediateThumbnailData: image.immediateThumbnailData,
                reference: nil, partialReference: nil, flags: image.flags
            ))
        }
        return reference
    }

}
