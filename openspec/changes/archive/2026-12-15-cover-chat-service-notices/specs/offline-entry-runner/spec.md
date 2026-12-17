## ADDED Requirements

### Requirement: Chat service notices and channel retention
Level 9 SHALL store accepted incoming service lines before delivering the build-specific chat payload and preserve channel membership on a denied leave.

#### Scenario: Incoming player achievement
- **WHEN** an achievement line arrives with a sender and line ID
- **THEN** the listener can read its text by ID during the callback

#### Scenario: Forever channel refuses a leave
- **WHEN** LeaveChannelByName targets a joined channel marked leavePrevented
- **THEN** the client emits CHAT_MSG_CHANNEL_LEAVE_PREVENTED with the name alone and retains the channel
