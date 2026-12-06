## ADDED Requirements

### Requirement: Census rev 4 records frame object types
At the end of a complete walk the census SHALL record, as rev 4, `objTypes`: for each named frame whose own metatable's `GetObjectType` answers a type other than its kind, that type. `ct census` SHALL set it on the frame entry of the manifest as `objType`, and the client slice SHALL carry it. A rev 3 record SHALL read as before.

#### Scenario: ChatFrame1
- **WHEN** a census completes on a client where `ChatFrame1:GetObjectType()` answers "Frame" and its metatable's `GetObjectType` answers "ScrollingMessageFrame"
- **THEN** the stored census has `rev = 4` and `objTypes.ChatFrame1` "ScrollingMessageFrame", and `UIParent` has no entry
