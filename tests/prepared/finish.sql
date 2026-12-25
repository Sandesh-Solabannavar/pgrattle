-- One half of them is committed, and the other rolled back.
\c - joe
:odd prepared 'of joe';
\c - postgres
:odd prepared 'rows';
:even prepared 'new tables';
:odd prepared 'changes';
:even prepared 'locks';
\c shop
:even prepared 'in shop';
\c postgres
