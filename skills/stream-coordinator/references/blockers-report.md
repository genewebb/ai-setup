# Blockers report

Read this for `/stream-coordinator blockers`. The command is read-only. Answer in this order:

1. **What only the owner can clear:** open gates (with the command from `owner\gates.md`), silent sessions, and scope
   decisions.
2. **Throughput limits:**
   - planned count against live authors;
   - buildable-now count (ticketed, with every dependency built or later) against live builders;
   - open inbox items per role.
3. **Chains waiting on a ticket:** each blocked task, what it waits for, and that task's state and claim.
4. **Per group:** what is left before it closes, in order.
5. **Not blockers:** false flags, with the reason each is one.
