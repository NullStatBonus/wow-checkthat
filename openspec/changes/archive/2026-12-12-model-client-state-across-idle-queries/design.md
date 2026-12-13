## Decisions
Bind delayed work to the mailbox and its original row. Stage sparse attachments in slot order and commit before firing events. Preserve character and pet selection separately. Keep faction identities stable as display indices change. Resolve tracking membership independently of the single selected destination. Keep all live values fixed.

## Non-Goals
Issues #727 through #730 cover fixture-driven operations. Server timing, partial mail delivery, automatic route choice, unsupplied talent catalogs and complete faction header rendering remain outside these models under #547 and #681.
