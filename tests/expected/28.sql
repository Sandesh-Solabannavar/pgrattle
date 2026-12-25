-- XML: how it is read, checked, written, searched and made from tables.
select xmlelement(name a, decode(repeat('00ff', 60),'hex'));
select xmlelement(name a, xmlattributes('é"<>&'||chr(10)||chr(9)||chr(13) as "b", E'\\x00ff'::bytea as c), 'é"<>&'||chr(10)||chr(9)||chr(13));
set xmlbinary=hex; select xmlelement(name a, E'\\x00ff'::bytea), xmlforest(decode(repeat('00ff', 60),'hex') as x);
select xmltext('é"<>&'||chr(10)||chr(9)||chr(13)||'''');
select xmlelement(name a, array[[1,2],[3,null]], '{}'::int[], array['<'], 1.50, 1e20::float8, '1 day'::interval, '12:00'::time, row(1,2), '{"a":1}'::jsonb, null);
select xmlelement(name a, '2020-01-01 00:00:00+00'::timestamptz, '0044-01-01 BC'::date, '2020-01-01 00:00:00.5'::timestamp, '10000-01-01'::date);
select xmlelement(name a, 'infinity'::date);
select xmlelement(name a, 'infinity'::timestamptz);
create domain db as bool; select xmlelement(name a, true::db, array[true]);
select xmlelement(name a, xmlattributes(array['<','"'] as b));
select xmlelement(name "é b:c", xmlattributes(1 as "xml:lang")), xmlelement(name "a.b"), xmlforest(1 as "a b");
select xmlserialize(content '<a> <b/> </a>' as int);
select '<a/>'::xml = '<a/>'::xml;
select distinct '<a/>'::xml;
select '<a/>'::xml::text, '<a/>'::text::xml, '<a/>'::varchar(2)::xml;
select xmlconcat('<?xml version="1.1"?><a/>', '<?xml version="1.1"?><b/>'), xmlconcat('<?xml version="1.0" standalone="yes"?><a/>'), xmlconcat(null);
select xmlroot('<?xml version="1.1" standalone="yes"?><a/>', version no value), xmlroot('<a/>', version '1.1'), xmlroot('<a/>', version null, standalone no);
select '<?xml version="1.0"?>
<a/>'::xml, '<?xml version="1.0" encoding="latin1"?><a/>'::xml, '<?xml version="1.0"?><a/>'::xml::text, '<?xml version="1.1"?>
<a/>'::xml;
select '<?xml?><a/>'::xml; select '<?xml version=1.0?><a/>'::xml; select '<?xml version="1.0"encoding="x"?><a/>'::xml;select '<?xml version="1.0" encoding=x?><a/>'::xml;
\set d '<r xmlns:p="u:p" xmlns="u:d"><p:a x="1" p:y="2">t1<b/>t2</p:a><!--c--><?pi data?><c><![CDATA[<cd>]]>z</c><n>12</n><n>3.5</n></r>'
\set e '<r><a id="1" x="é">one</a><a id="2">two</a><b><c>3</c><c>4</c></b></r>'
select xpath('//a', '<n:r xmlns:n="q"><a><n:b n:c="1"/></a></n:r>');
select xpath('//n:b', '<n:r xmlns:n="q"><a><n:b n:c="1"/></a></n:r>', '{{n,q}}');
select xpath('//d:c/node()', :'d', '{{d,u:d}}');
select xpath('//d:c/text()', :'d', '{{d,u:d}}');
select xpath('//d:n', :'d', '{{d,u:d}}');
select xpath('//comment()', :'d'), xpath('//processing-instruction()', :'d'), xpath('//processing-instruction("pi")', :'d');
select xpath('//@*', :'d');
select xpath('namespace::*', :'d'), xpath('/*/namespace::*', :'d'), xpath('/*/namespace::p', :'d');
select xpath('/*/*/namespace::node()', :'d');
select xpath('count(//a)', :'e'), xpath('sum(//c)', :'e'), xpath('1 div 0', :'e'), xpath('-1 div 0', :'e'), xpath('0 div 0', :'e'), xpath('string(1 div 3)', :'e'), xpath('string(1000000000000)', :'e'), xpath('string(0.0000001)', :'e'), xpath('string(123456789.125)', :'e'), xpath('string(-0.5)', :'e'), xpath('string(2147483648)',:'e'), xpath('string(1e3)',:'e');
select xpath('string(1234567.1)', :'e'), xpath('string(0.1)', :'e'), xpath('string(1.5e10)', :'e'), xpath('string(12345678901234567890)', :'e'),  xpath('string(0.00001)', :'e'), xpath('string(0.000012345)', :'e'),  xpath('string(100.10)', :'e');
select xpath('1 = 1', :'e'), xpath('//a = "two"', :'e'), xpath('"é&"', :'e'), xpath('not(//z)', :'e'), xpath('//a[2]', :'e'), xpath('//a[last()]/@id', :'e'), xpath('//c[position()=2]', :'e');
select xpath('//a[@x]', :'e');
select xpath('//a | //c', :'e'), xpath('//c | //a', :'e'), xpath('(//c)[1]', :'e'), xpath('//b/preceding-sibling::*', :'e'), xpath('//b/preceding-sibling::*[1]', :'e'), xpath('//c/ancestor::*', :'e'), xpath('//c[1]/following::node()', :'e');
select xpath('//a[', :'e');
select xpath('foo(', :'e');
select xpath('foo()', :'e');
select xpath('$x', :'e');
select xpath('//q:a', :'e');
select xpath('count(1)', :'e');
select xpath('count()', :'e');
select xpath('1 +', :'e');
select xpath('/a b', :'e');
select xpath('"abc', :'e');
select xpath('foo::a', :'e');
select xpath('substring("12345", 1.5, 2.6)', :'e'), xpath('substring("12345", 0 div 0, 3)', :'e'),xpath('substring("12345", 0, 3)', :'e'),xpath('substring("12345", -42, 1 div 0)', :'e'), xpath('normalize-space("  a  b ")', :'e'), xpath('translate("bar","abc","AB")', :'e'), xpath('concat(1,"a",true())', :'e'), xpath('substring-before("1999/04","/")', :'e'), xpath('substring-after("1999/04","/")', :'e'), xpath('string-length("é2")', :'e'), xpath('starts-with("ab","a")', :'e'), xpath('contains("ab","c")', :'e');
select xpath('round(2.5)', :'e'), xpath('round(-2.5)', :'e'), xpath('floor(-2.5)', :'e'), xpath('ceiling(2.1)', :'e'), xpath('5 mod 2', :'e'), xpath('-5 mod 2', :'e'), xpath('5 mod -2', :'e'), xpath('1.5 mod 0.5', :'e'), xpath('5 mod 0', :'e'), xpath('- 3', :'e'), xpath('--3', :'e'), xpath('number("a")', :'e'), xpath('number(" 12 ")', :'e'), xpath('number("1e3")', :'e'), xpath('number("+1")', :'e'), xpath('number("")', :'e');
select xpath('name(/*)', :'d'), xpath('local-name(//@*[2])', :'d'), xpath('name(//@*[2])', :'d'), xpath('namespace-uri(/*)', :'d'), xpath('name(//processing-instruction())', :'d'), xpath('name(//text())', :'d'), xpath('id("1")', :'e'), xpath('lang("en")', '<a xml:lang="en-US"/>'), xpath('//*[lang("en")]', '<a xml:lang="en-US"/>'), xpath('//@xml:lang', '<a xml:lang="en-US"/>');
select xpath('.', :'e'), xpath('..', :'e'), xpath('/', :'e');
select xpath('//a/text()', '<a>x&amp;y<![CDATA[z]]></a>'), xpath('string(//a)', '<a>x&amp;y<![CDATA[z]]></a>'), xpath('//a', E'<a b="x&#10;y&#9;z">x&#13;y</a>');
select xpath('1 < 2 and 2 <= 2 or 3 > 4', :'e'), xpath('1 != 1', :'e'), xpath('//c > 3', :'e'), xpath('//c != //a', :'e'), xpath('"1" = 1', :'e'), xpath('true() = "x"', :'e'), xpath('boolean(//z)', :'e'), xpath('boolean("")', :'e'), xpath('//c = 4', :'e'), xpath('//z = //z', :'e'), xpath('//z = false()', :'e');
select xpath('*[1]/a[1]/following-sibling::a', :'e'), xpath('/r/b/c[.="4"]', :'e'), xpath('/descendant-or-self::node()/@id', :'e'), xpath('/r/a[@id="2"]/self::a', :'e'), xpath('/r/a/self::b', :'e'), xpath('//c/parent::b', :'e'), xpath('//c/..', :'e'), xpath('//a[@id=2][1]', :'e');
select xpath('/r/*[self::a or self::b][position() mod 2 = 1]', :'e');
select xpath('current()', :'e');
select xpath('1.', :'e'), xpath('.5', :'e'), xpath('div', :'e'), xpath('div div div', '<div>4</div>'), xpath('* * *', '<div>4</div>');
select xpath('//a[1', :'e');
select xpath('/r/', :'e');
select xpath('//', :'e');
select xpath(' ', :'e');
select xpath('a:', :'e');
select xpath('not()', :'e');
select xpath('concat("a")', :'e');
select xpath('//a/@id + 1', :'e');
select xpath('string(//a/@id + 1)', :'e');
select xpath('text() | 1', :'e');
select xpath('(1)/a', :'e');
select xpath('"a"[1]', :'e');
select xpath('id("x")', '<a/>'), xpath('comment()', '<a/>');
select xpath_exists('//z', :'e'), xpath_exists('//a', :'e'), xpath_exists('1', :'e'), xpath_exists('false()', :'e');
select xpath('/', '<a><b/></a><!--x-->');
select xpath('/a:b/x', '<a:b xmlns:a="1:"/>', '{{a,NULL}}');
select xpath('/a:b/x', '<a:b xmlns:a="1:"/>', '{a,b}');
select xpath('/xml:b', '<a/>');
select xmlparse(document '<p:a xmlns:p="u:"></b>');
select xmlparse(document '<p:a xmlns:p="u:"><p:b></p:a>');
select xmlparse(document '<a>xx]]>y</a>');
select xmlparse(document '<a xmlns:x="u:" xmlns:x="u:"/>');
select xmlparse(document '<a xmlns="u:" xmlns="u:"/>');
select xmlparse(document '<a xx:b="u:" xx:b="u:"/>');
select xpath('/', '<a xmlns:p="b c"/>');
select xpath('/', '<a xmlns="b c"/>');
select xpath('/', '<a xmlns:p="bc"/>');
select xpath('/', '<a xmlns:p="bc"><p:x/></a>');
select xpath('/', '<a xmlns:p="u:" xmlns="u:2"><p:x q="''"/></a>');
select xpath('//p:x', '<a xmlns:p="u:" xmlns="u:2"><p:x q="''"><y/></p:x></a>', '{{p,u:}}');
select xpath('//d:y', '<a xmlns:p="u:" xmlns="u:2"><p:x q="''"><y p:z="1"/></p:x></a>', '{{d,u:2}}');
select repeat('<a>', 256)::xml;
select (repeat('<a>', 256) || repeat('</a>', 256))::xml is null;
select (repeat('<a>', 257) || repeat('</a>', 257))::xml is null;
\echo '@@@ document <a>'
select xmlparse(document E'<a>');
select xpath('/', E'<a>'::text::xml);
\echo '@@@ content <a>'
select xmlparse(content E'<a>');
\echo '@@@ document <a'
select xmlparse(document E'<a');
select xpath('/', E'<a'::text::xml);
\echo '@@@ content <a'
select xmlparse(content E'<a');
\echo '@@@ document <a b'
select xmlparse(document E'<a b');
select xpath('/', E'<a b'::text::xml);
\echo '@@@ content <a b'
select xmlparse(content E'<a b');
\echo '@@@ document <a b='
select xmlparse(document E'<a b=');
select xpath('/', E'<a b='::text::xml);
\echo '@@@ content <a b='
select xmlparse(content E'<a b=');
\echo '@@@ document <a b=1/>'
select xmlparse(document E'<a b=1/>');
select xpath('/', E'<a b=1/>'::text::xml);
\echo '@@@ content <a b=1/>'
select xmlparse(content E'<a b=1/>');
\echo '@@@ document <a b="1'
select xmlparse(document E'<a b="1');
select xpath('/', E'<a b="1'::text::xml);
\echo '@@@ content <a b="1'
select xmlparse(content E'<a b="1');
\echo '@@@ document <a b="1" b="2"/>'
select xmlparse(document E'<a b="1" b="2"/>');
select xpath('/', E'<a b="1" b="2"/>'::text::xml);
\echo '@@@ content <a b="1" b="2"/>'
select xmlparse(content E'<a b="1" b="2"/>');
\echo '@@@ document <a b="<"/>'
select xmlparse(document E'<a b="<"/>');
select xpath('/', E'<a b="<"/>'::text::xml);
\echo '@@@ content <a b="<"/>'
select xmlparse(content E'<a b="<"/>');
\echo '@@@ document <a b="1"c="2"/>'
select xmlparse(document E'<a b="1"c="2"/>');
select xpath('/', E'<a b="1"c="2"/>'::text::xml);
\echo '@@@ content <a b="1"c="2"/>'
select xmlparse(content E'<a b="1"c="2"/>');
\echo '@@@ document <a>x</a'
select xmlparse(document E'<a>x</a');
select xpath('/', E'<a>x</a'::text::xml);
\echo '@@@ content <a>x</a'
select xmlparse(content E'<a>x</a');
\echo '@@@ document </a>'
select xmlparse(document E'</a>');
select xpath('/', E'</a>'::text::xml);
\echo '@@@ content </a>'
select xmlparse(content E'</a>');
\echo '@@@ document x</a>'
select xmlparse(document E'x</a>');
select xpath('/', E'x</a>'::text::xml);
\echo '@@@ content x</a>'
select xmlparse(content E'x</a>');
\echo '@@@ document <a></b></a>'
select xmlparse(document E'<a></b></a>');
select xpath('/', E'<a></b></a>'::text::xml);
\echo '@@@ content <a></b></a>'
select xmlparse(content E'<a></b></a>');
\echo '@@@ document <a><b></a>'
select xmlparse(document E'<a><b></a>');
select xpath('/', E'<a><b></a>'::text::xml);
\echo '@@@ content <a><b></a>'
select xmlparse(content E'<a><b></a>');
\echo '@@@ document <!-- x'
select xmlparse(document E'<!-- x');
select xpath('/', E'<!-- x'::text::xml);
\echo '@@@ content <!-- x'
select xmlparse(content E'<!-- x');
\echo '@@@ document <!-- a--b --><a/>'
select xmlparse(document E'<!-- a--b --><a/>');
select xpath('/', E'<!-- a--b --><a/>'::text::xml);
\echo '@@@ content <!-- a--b --><a/>'
select xmlparse(content E'<!-- a--b --><a/>');
\echo '@@@ document <a><!-- x</a>'
select xmlparse(document E'<a><!-- x</a>');
select xpath('/', E'<a><!-- x</a>'::text::xml);
\echo '@@@ content <a><!-- x</a>'
select xmlparse(content E'<a><!-- x</a>');
\echo '@@@ document <a><![CDATA[x</a>'
select xmlparse(document E'<a><![CDATA[x</a>');
select xpath('/', E'<a><![CDATA[x</a>'::text::xml);
\echo '@@@ content <a><![CDATA[x</a>'
select xmlparse(content E'<a><![CDATA[x</a>');
\echo '@@@ document <a>]]></a>'
select xmlparse(document E'<a>]]></a>');
select xpath('/', E'<a>]]></a>'::text::xml);
\echo '@@@ content <a>]]></a>'
select xmlparse(content E'<a>]]></a>');
\echo '@@@ document <a>&#0;</a>'
select xmlparse(document E'<a>&#0;</a>');
select xpath('/', E'<a>&#0;</a>'::text::xml);
\echo '@@@ content <a>&#0;</a>'
select xmlparse(content E'<a>&#0;</a>');
\echo '@@@ document <a>&#xZ;</a>'
select xmlparse(document E'<a>&#xZ;</a>');
select xpath('/', E'<a>&#xZ;</a>'::text::xml);
\echo '@@@ content <a>&#xZ;</a>'
select xmlparse(content E'<a>&#xZ;</a>');
\echo '@@@ document <a>&#65</a>'
select xmlparse(document E'<a>&#65</a>');
select xpath('/', E'<a>&#65</a>'::text::xml);
\echo '@@@ content <a>&#65</a>'
select xmlparse(content E'<a>&#65</a>');
\echo '@@@ document <a>&amp</a>'
select xmlparse(document E'<a>&amp</a>');
select xpath('/', E'<a>&amp</a>'::text::xml);
\echo '@@@ content <a>&amp</a>'
select xmlparse(content E'<a>&amp</a>');
\echo '@@@ document <a>&lt;</a>'
select xmlparse(document E'<a>&lt;</a>');
select xpath('/', E'<a>&lt;</a>'::text::xml);
\echo '@@@ content <a>&lt;</a>'
select xmlparse(content E'<a>&lt;</a>');
\echo '@@@ document <?x'
select xmlparse(document E'<?x');
select xpath('/', E'<?x'::text::xml);
\echo '@@@ content <?x'
select xmlparse(content E'<?x');
\echo '@@@ document <?x y'
select xmlparse(document E'<?x y');
select xpath('/', E'<?x y'::text::xml);
\echo '@@@ content <?x y'
select xmlparse(content E'<?x y');
\echo '@@@ document <?xml version="1.0"?>'
select xmlparse(document E'<?xml version="1.0"?>');
select xpath('/', E'<?xml version="1.0"?>'::text::xml);
\echo '@@@ content <?xml version="1.0"?>'
select xmlparse(content E'<?xml version="1.0"?>');
\echo '@@@ document <a><?xml version="1.0"?></a>'
select xmlparse(document E'<a><?xml version="1.0"?></a>');
select xpath('/', E'<a><?xml version="1.0"?></a>'::text::xml);
\echo '@@@ content <a><?xml version="1.0"?></a>'
select xmlparse(content E'<a><?xml version="1.0"?></a>');
\echo '@@@ document <?XML a?><a/>'
select xmlparse(document E'<?XML a?><a/>');
select xpath('/', E'<?XML a?><a/>'::text::xml);
\echo '@@@ content <?XML a?><a/>'
select xmlparse(content E'<?XML a?><a/>');
\echo '@@@ document <a:b:c/>'
select xmlparse(document E'<a:b:c/>');
select xpath('/', E'<a:b:c/>'::text::xml);
\echo '@@@ content <a:b:c/>'
select xmlparse(content E'<a:b:c/>');
\echo '@@@ document <a x:y="1"/>'
select xmlparse(document E'<a x:y="1"/>');
select xpath('/', E'<a x:y="1"/>'::text::xml);
\echo '@@@ content <a x:y="1"/>'
select xmlparse(content E'<a x:y="1"/>');
\echo '@@@ document <1a/>'
select xmlparse(document E'<1a/>');
select xpath('/', E'<1a/>'::text::xml);
\echo '@@@ content <1a/>'
select xmlparse(content E'<1a/>');
\echo '@@@ document < a/>'
select xmlparse(document E'< a/>');
select xpath('/', E'< a/>'::text::xml);
\echo '@@@ content < a/>'
select xmlparse(content E'< a/>');
\echo '@@@ document <a / >'
select xmlparse(document E'<a / >');
select xpath('/', E'<a / >'::text::xml);
\echo '@@@ content <a / >'
select xmlparse(content E'<a / >');
\echo '@@@ document <a b="&x;"/>'
select xmlparse(document E'<a b="&x;"/>');
select xpath('/', E'<a b="&x;"/>'::text::xml);
\echo '@@@ content <a b="&x;"/>'
select xmlparse(content E'<a b="&x;"/>');
\echo '@@@ document <a b="&"/>'
select xmlparse(document E'<a b="&"/>');
select xpath('/', E'<a b="&"/>'::text::xml);
\echo '@@@ content <a b="&"/>'
select xmlparse(content E'<a b="&"/>');
\echo '@@@ document <!DOCTYPE'
select xmlparse(document E'<!DOCTYPE');
select xpath('/', E'<!DOCTYPE'::text::xml);
\echo '@@@ content <!DOCTYPE'
select xmlparse(content E'<!DOCTYPE');
\echo '@@@ document <!DOCTYPE a'
select xmlparse(document E'<!DOCTYPE a');
select xpath('/', E'<!DOCTYPE a'::text::xml);
\echo '@@@ content <!DOCTYPE a'
select xmlparse(content E'<!DOCTYPE a');
\echo '@@@ document <!DOCTYPE a ['
select xmlparse(document E'<!DOCTYPE a [');
select xpath('/', E'<!DOCTYPE a ['::text::xml);
\echo '@@@ content <!DOCTYPE a ['
select xmlparse(content E'<!DOCTYPE a [');
\echo '@@@ document <!DOCTYPE a [<!ENTITY x "y">]><a>&x;</a>'
select xmlparse(document E'<!DOCTYPE a [<!ENTITY x "y">]><a>&x;</a>');
select xpath('/', E'<!DOCTYPE a [<!ENTITY x "y">]><a>&x;</a>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!ENTITY x "y">]><a>&x;</a>'
select xmlparse(content E'<!DOCTYPE a [<!ENTITY x "y">]><a>&x;</a>');
\echo '@@@ document <!DOCTYPE a [<!ELEMENT a (b)>]><a/>'
select xmlparse(document E'<!DOCTYPE a [<!ELEMENT a (b)>]><a/>');
select xpath('/', E'<!DOCTYPE a [<!ELEMENT a (b)>]><a/>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!ELEMENT a (b)>]><a/>'
select xmlparse(content E'<!DOCTYPE a [<!ELEMENT a (b)>]><a/>');
\echo '@@@ document <!DOCTYPE a [<!FOO>]><a/>'
select xmlparse(document E'<!DOCTYPE a [<!FOO>]><a/>');
select xpath('/', E'<!DOCTYPE a [<!FOO>]><a/>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!FOO>]><a/>'
select xmlparse(content E'<!DOCTYPE a [<!FOO>]><a/>');
\echo '@@@ document <!DOCTYPE a [<!ENTITY x SYSTEM "f">]><a>&x;</a>'
select xmlparse(document E'<!DOCTYPE a [<!ENTITY x SYSTEM "f">]><a>&x;</a>');
select xpath('/', E'<!DOCTYPE a [<!ENTITY x SYSTEM "f">]><a>&x;</a>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!ENTITY x SYSTEM "f">]><a>&x;</a>'
select xmlparse(content E'<!DOCTYPE a [<!ENTITY x SYSTEM "f">]><a>&x;</a>');
\echo '@@@ document <!DOCTYPE a [<!ATTLIST a b CDATA "c">]><a/>'
select xmlparse(document E'<!DOCTYPE a [<!ATTLIST a b CDATA "c">]><a/>');
select xpath('/', E'<!DOCTYPE a [<!ATTLIST a b CDATA "c">]><a/>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!ATTLIST a b CDATA "c">]><a/>'
select xmlparse(content E'<!DOCTYPE a [<!ATTLIST a b CDATA "c">]><a/>');
\echo '@@@ document <a>\\x01</a>'
select xmlparse(document E'<a>\x01</a>');
select xpath('/', E'<a>\x01</a>'::text::xml);
\echo '@@@ content <a>\\x01</a>'
select xmlparse(content E'<a>\x01</a>');
\echo '@@@ document <a/>x'
select xmlparse(document E'<a/>x');
select xpath('/', E'<a/>x'::text::xml);
\echo '@@@ content <a/>x'
select xmlparse(content E'<a/>x');
\echo '@@@ document <a/><b/>'
select xmlparse(document E'<a/><b/>');
select xpath('/', E'<a/><b/>'::text::xml);
\echo '@@@ content <a/><b/>'
select xmlparse(content E'<a/><b/>');
\echo '@@@ document '
select xmlparse(document E'');
select xpath('/', E''::text::xml);
\echo '@@@ content '
select xmlparse(content E'');
\echo '@@@ document   '
select xmlparse(document E'  ');
select xpath('/', E'  '::text::xml);
\echo '@@@ content   '
select xmlparse(content E'  ');
\echo '@@@ document <a/> <!-- c --><?p q?>'
select xmlparse(document E'<a/> <!-- c --><?p q?>');
select xpath('/', E'<a/> <!-- c --><?p q?>'::text::xml);
\echo '@@@ content <a/> <!-- c --><?p q?>'
select xmlparse(content E'<a/> <!-- c --><?p q?>');
\echo '@@@ document x<a/>'
select xmlparse(document E'x<a/>');
select xpath('/', E'x<a/>'::text::xml);
\echo '@@@ content x<a/>'
select xmlparse(content E'x<a/>');
\echo '@@@ document <a>\\n<b>\\n</a>\\n'
select xmlparse(document E'<a>\n<b>\n</a>\n');
select xpath('/', E'<a>\n<b>\n</a>\n'::text::xml);
\echo '@@@ content <a>\\n<b>\\n</a>\\n'
select xmlparse(content E'<a>\n<b>\n</a>\n');
\echo '@@@ document <a>\\n&x;\\n</a>'
select xmlparse(document E'<a>\n&x;\n</a>');
select xpath('/', E'<a>\n&x;\n</a>'::text::xml);
\echo '@@@ content <a>\\n&x;\\n</a>'
select xmlparse(content E'<a>\n&x;\n</a>');
\echo '@@@ document a & b'
select xmlparse(document E'a & b');
select xpath('/', E'a & b'::text::xml);
\echo '@@@ content a & b'
select xmlparse(content E'a & b');
\echo '@@@ document a < b'
select xmlparse(document E'a < b');
select xpath('/', E'a < b'::text::xml);
\echo '@@@ content a < b'
select xmlparse(content E'a < b');
\echo '@@@ document <a xmlns:x="">'
select xmlparse(document E'<a xmlns:x="">');
select xpath('/', E'<a xmlns:x="">'::text::xml);
\echo '@@@ content <a xmlns:x="">'
select xmlparse(content E'<a xmlns:x="">');
\echo '@@@ document <a xmlns:x=""/>'
select xmlparse(document E'<a xmlns:x=""/>');
select xpath('/', E'<a xmlns:x=""/>'::text::xml);
\echo '@@@ content <a xmlns:x=""/>'
select xmlparse(content E'<a xmlns:x=""/>');
\echo '@@@ document <x:a xmlns:x="u" x:b="1"/>'
select xmlparse(document E'<x:a xmlns:x="u" x:b="1"/>');
select xpath('/', E'<x:a xmlns:x="u" x:b="1"/>'::text::xml);
\echo '@@@ content <x:a xmlns:x="u" x:b="1"/>'
select xmlparse(content E'<x:a xmlns:x="u" x:b="1"/>');
\echo '@@@ document <a xmlns:p="u" xmlns:q="u" p:x="1" q:x="2"/>'
select xmlparse(document E'<a xmlns:p="u" xmlns:q="u" p:x="1" q:x="2"/>');
select xpath('/', E'<a xmlns:p="u" xmlns:q="u" p:x="1" q:x="2"/>'::text::xml);
\echo '@@@ content <a xmlns:p="u" xmlns:q="u" p:x="1" q:x="2"/>'
select xmlparse(content E'<a xmlns:p="u" xmlns:q="u" p:x="1" q:x="2"/>');
\echo '@@@ document <a xmlns:xml="u"/>'
select xmlparse(document E'<a xmlns:xml="u"/>');
select xpath('/', E'<a xmlns:xml="u"/>'::text::xml);
\echo '@@@ content <a xmlns:xml="u"/>'
select xmlparse(content E'<a xmlns:xml="u"/>');
\echo '@@@ document <a xmlns:xmlns="u"/>'
select xmlparse(document E'<a xmlns:xmlns="u"/>');
select xpath('/', E'<a xmlns:xmlns="u"/>'::text::xml);
\echo '@@@ content <a xmlns:xmlns="u"/>'
select xmlparse(content E'<a xmlns:xmlns="u"/>');
\echo '@@@ document <a></a >'
select xmlparse(document E'<a></a >');
select xpath('/', E'<a></a >'::text::xml);
\echo '@@@ content <a></a >'
select xmlparse(content E'<a></a >');
\echo '@@@ document <a></ a>'
select xmlparse(document E'<a></ a>');
select xpath('/', E'<a></ a>'::text::xml);
\echo '@@@ content <a></ a>'
select xmlparse(content E'<a></ a>');
\echo '@@@ document <a\\tb="1"\\n/>'
select xmlparse(document E'<a\tb="1"\n/>');
select xpath('/', E'<a\tb="1"\n/>'::text::xml);
\echo '@@@ content <a\\tb="1"\\n/>'
select xmlparse(content E'<a\tb="1"\n/>');
\echo '@@@ document <a>&#x110000;</a>'
select xmlparse(document E'<a>&#x110000;</a>');
select xpath('/', E'<a>&#x110000;</a>'::text::xml);
\echo '@@@ content <a>&#x110000;</a>'
select xmlparse(content E'<a>&#x110000;</a>');
\echo '@@@ document <a>&#xD800;</a>'
select xmlparse(document E'<a>&#xD800;</a>');
select xpath('/', E'<a>&#xD800;</a>'::text::xml);
\echo '@@@ content <a>&#xD800;</a>'
select xmlparse(content E'<a>&#xD800;</a>');
\echo '@@@ document <a><b><c></a>'
select xmlparse(document E'<a><b><c></a>');
select xpath('/', E'<a><b><c></a>'::text::xml);
\echo '@@@ content <a><b><c></a>'
select xmlparse(content E'<a><b><c></a>');
\echo '@@@ document <!DOCTYPE a [<!ENTITY x "<b>">]><a>&x;</a>'
select xmlparse(document E'<!DOCTYPE a [<!ENTITY x "<b>">]><a>&x;</a>');
select xpath('/', E'<!DOCTYPE a [<!ENTITY x "<b>">]><a>&x;</a>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!ENTITY x "<b>">]><a>&x;</a>'
select xmlparse(content E'<!DOCTYPE a [<!ENTITY x "<b>">]><a>&x;</a>');
\echo '@@@ document <!DOCTYPE a [<!ENTITY x "<b/>">]><a>&x;</a>'
select xmlparse(document E'<!DOCTYPE a [<!ENTITY x "<b/>">]><a>&x;</a>');
select xpath('/', E'<!DOCTYPE a [<!ENTITY x "<b/>">]><a>&x;</a>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!ENTITY x "<b/>">]><a>&x;</a>'
select xmlparse(content E'<!DOCTYPE a [<!ENTITY x "<b/>">]><a>&x;</a>');
\echo '@@@ document <![CDATA[x]]>'
select xmlparse(document E'<![CDATA[x]]>');
select xpath('/', E'<![CDATA[x]]>'::text::xml);
\echo '@@@ content <![CDATA[x]]>'
select xmlparse(content E'<![CDATA[x]]>');
\echo '@@@ document <!DOCTYPE a><!DOCTYPE a><a/>'
select xmlparse(document E'<!DOCTYPE a><!DOCTYPE a><a/>');
select xpath('/', E'<!DOCTYPE a><!DOCTYPE a><a/>'::text::xml);
\echo '@@@ content <!DOCTYPE a><!DOCTYPE a><a/>'
select xmlparse(content E'<!DOCTYPE a><!DOCTYPE a><a/>');
\echo '@@@ document <a>\\xe9</\\xe9></a>'
select xmlparse(document E'<a>é</é></a>');
select xpath('/', E'<a>é</é></a>'::text::xml);
\echo '@@@ content <a>\\xe9</\\xe9></a>'
select xmlparse(content E'<a>é</é></a>');
\echo '@@@ document <\\xe9/>'
select xmlparse(document E'<é/>');
select xpath('/', E'<é/>'::text::xml);
\echo '@@@ content <\\xe9/>'
select xmlparse(content E'<é/>');
\echo '@@@ document <a><!DOCTYPE a></a>'
select xmlparse(document E'<a><!DOCTYPE a></a>');
select xpath('/', E'<a><!DOCTYPE a></a>'::text::xml);
\echo '@@@ content <a><!DOCTYPE a></a>'
select xmlparse(content E'<a><!DOCTYPE a></a>');
\echo '@@@ document <a><!x></a>'
select xmlparse(document E'<a><!x></a>');
select xpath('/', E'<a><!x></a>'::text::xml);
\echo '@@@ content <a><!x></a>'
select xmlparse(content E'<a><!x></a>');
\echo '@@@ document <a b=">"/>'
select xmlparse(document E'<a b=">"/>');
select xpath('/', E'<a b=">"/>'::text::xml);
\echo '@@@ content <a b=">"/>'
select xmlparse(content E'<a b=">"/>');
\echo '@@@ document <a/'
select xmlparse(document E'<a/');
select xpath('/', E'<a/'::text::xml);
\echo '@@@ content <a/'
select xmlparse(content E'<a/');
\echo '@@@ document <a b="1"'
select xmlparse(document E'<a b="1"');
select xpath('/', E'<a b="1"'::text::xml);
\echo '@@@ content <a b="1"'
select xmlparse(content E'<a b="1"');
\echo '@@@ document <a b="1" '
select xmlparse(document E'<a b="1" ');
select xpath('/', E'<a b="1" '::text::xml);
\echo '@@@ content <a b="1" '
select xmlparse(content E'<a b="1" ');
\echo '@@@ document <a '
select xmlparse(document E'<a ');
select xpath('/', E'<a '::text::xml);
\echo '@@@ content <a '
select xmlparse(content E'<a ');
\echo '@@@ document <a></a'
select xmlparse(document E'<a></a');
select xpath('/', E'<a></a'::text::xml);
\echo '@@@ content <a></a'
select xmlparse(content E'<a></a');
\echo '@@@ document <a></'
select xmlparse(document E'<a></');
select xpath('/', E'<a></'::text::xml);
\echo '@@@ content <a></'
select xmlparse(content E'<a></');
\echo '@@@ document <a>xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx&yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy</a>'
select xmlparse(document E'<a>xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx&yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy</a>');
select xpath('/', E'<a>xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx&yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy</a>'::text::xml);
\echo '@@@ content <a>xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx&yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy</a>'
select xmlparse(content E'<a>xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx&yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy</a>');
\echo '@@@ document <?x?y?>'
select xmlparse(document E'<?x?y?>');
select xpath('/', E'<?x?y?>'::text::xml);
\echo '@@@ content <?x?y?>'
select xmlparse(content E'<?x?y?>');
\echo '@@@ document <?1?>'
select xmlparse(document E'<?1?>');
select xpath('/', E'<?1?>'::text::xml);
\echo '@@@ content <?1?>'
select xmlparse(content E'<?1?>');
\echo '@@@ document <a><?x'
select xmlparse(document E'<a><?x');
select xpath('/', E'<a><?x'::text::xml);
\echo '@@@ content <a><?x'
select xmlparse(content E'<a><?x');
\echo '@@@ document <!DOCTYPE a [%p;]><a/>'
select xmlparse(document E'<!DOCTYPE a [%p;]><a/>');
select xpath('/', E'<!DOCTYPE a [%p;]><a/>'::text::xml);
\echo '@@@ content <!DOCTYPE a [%p;]><a/>'
select xmlparse(content E'<!DOCTYPE a [%p;]><a/>');
\echo '@@@ document <!DOCTYPE a [<!ENTITY % p "<!ENTITY q \\r\\>">%p;]><a>&q;</a>'
select xmlparse(document E'<!DOCTYPE a [<!ENTITY % p "<!ENTITY q ''r''>">%p;]><a>&q;</a>');
select xpath('/', E'<!DOCTYPE a [<!ENTITY % p "<!ENTITY q ''r''>">%p;]><a>&q;</a>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!ENTITY % p "<!ENTITY q \\r\\>">%p;]><a>&q;</a>'
select xmlparse(content E'<!DOCTYPE a [<!ENTITY % p "<!ENTITY q ''r''>">%p;]><a>&q;</a>');
\echo '@@@ document <a>&#;</a>'
select xmlparse(document E'<a>&#;</a>');
select xpath('/', E'<a>&#;</a>'::text::xml);
\echo '@@@ content <a>&#;</a>'
select xmlparse(content E'<a>&#;</a>');
\echo '@@@ document <a>&;</a>'
select xmlparse(document E'<a>&;</a>');
select xpath('/', E'<a>&;</a>'::text::xml);
\echo '@@@ content <a>&;</a>'
select xmlparse(content E'<a>&;</a>');
\echo '@@@ document <a>&x</a>'
select xmlparse(document E'<a>&x</a>');
select xpath('/', E'<a>&x</a>'::text::xml);
\echo '@@@ content <a>&x</a>'
select xmlparse(content E'<a>&x</a>');
\echo '@@@ document <a b=""/>'
select xmlparse(document E'<a b=""/>');
select xpath('/', E'<a b=""/>'::text::xml);
\echo '@@@ content <a b=""/>'
select xmlparse(content E'<a b=""/>');
\echo '@@@ document <a b=\\"\\/>'
select xmlparse(document E'<a b=''"''/>');
select xpath('/', E'<a b=''"''/>'::text::xml);
\echo '@@@ content <a b=\\"\\/>'
select xmlparse(content E'<a b=''"''/>');
\echo '@@@ document <a b = "1"/>'
select xmlparse(document E'<a b = "1"/>');
select xpath('/', E'<a b = "1"/>'::text::xml);
\echo '@@@ content <a b = "1"/>'
select xmlparse(content E'<a b = "1"/>');
\echo '@@@ document <a =/>'
select xmlparse(document E'<a =/>');
select xpath('/', E'<a =/>'::text::xml);
\echo '@@@ content <a =/>'
select xmlparse(content E'<a =/>');
\echo '@@@ document <a "x"/>'
select xmlparse(document E'<a "x"/>');
select xpath('/', E'<a "x"/>'::text::xml);
\echo '@@@ content <a "x"/>'
select xmlparse(content E'<a "x"/>');
\echo '@@@ document <!DOCTYPE a [<!ENTITY x "y"]><a/>'
select xmlparse(document E'<!DOCTYPE a [<!ENTITY x "y"]><a/>');
select xpath('/', E'<!DOCTYPE a [<!ENTITY x "y"]><a/>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!ENTITY x "y"]><a/>'
select xmlparse(content E'<!DOCTYPE a [<!ENTITY x "y"]><a/>');
\echo '@@@ document <!DOCTYPE a [<!ENTITY x>]><a/>'
select xmlparse(document E'<!DOCTYPE a [<!ENTITY x>]><a/>');
select xpath('/', E'<!DOCTYPE a [<!ENTITY x>]><a/>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!ENTITY x>]><a/>'
select xmlparse(content E'<!DOCTYPE a [<!ENTITY x>]><a/>');
\echo '@@@ document <!DOCTYPE a PUBLIC "x"><a/>'
select xmlparse(document E'<!DOCTYPE a PUBLIC "x"><a/>');
select xpath('/', E'<!DOCTYPE a PUBLIC "x"><a/>'::text::xml);
\echo '@@@ content <!DOCTYPE a PUBLIC "x"><a/>'
select xmlparse(content E'<!DOCTYPE a PUBLIC "x"><a/>');
\echo '@@@ document <!DOCTYPE a PUBLIC "x" "y"><a/>'
select xmlparse(document E'<!DOCTYPE a PUBLIC "x" "y"><a/>');
select xpath('/', E'<!DOCTYPE a PUBLIC "x" "y"><a/>'::text::xml);
\echo '@@@ content <!DOCTYPE a PUBLIC "x" "y"><a/>'
select xmlparse(content E'<!DOCTYPE a PUBLIC "x" "y"><a/>');
\echo '@@@ document <!DOCTYPE a SYSTEM "y"><a>&z;</a>'
select xmlparse(document E'<!DOCTYPE a SYSTEM "y"><a>&z;</a>');
select xpath('/', E'<!DOCTYPE a SYSTEM "y"><a>&z;</a>'::text::xml);
\echo '@@@ content <!DOCTYPE a SYSTEM "y"><a>&z;</a>'
select xmlparse(content E'<!DOCTYPE a SYSTEM "y"><a>&z;</a>');
\echo '@@@ document <!DOCTYPE a [<!ENTITY x "a&#38;b">]><a>&x;</a>'
select xmlparse(document E'<!DOCTYPE a [<!ENTITY x "a&#38;b">]><a>&x;</a>');
select xpath('/', E'<!DOCTYPE a [<!ENTITY x "a&#38;b">]><a>&x;</a>'::text::xml);
\echo '@@@ content <!DOCTYPE a [<!ENTITY x "a&#38;b">]><a>&x;</a>'
select xmlparse(content E'<!DOCTYPE a [<!ENTITY x "a&#38;b">]><a>&x;</a>');
\pset null ''

-- Values that are kept, joined and read as rows.
create table papers (id int, body xml default '<none/>', dom date);
insert into papers values (1, '<p n="1"><t>one</t><t>two</t></p>', '2024-02-03'), (2, 'just <b>text</b>', null), (3, null, '2024-12-25');
insert into papers (id) values (4);
insert into papers values (5, '<p>');
copy papers to stdout;
copy papers (id, body) from stdin;
6	<?xml version="1.0" encoding="UTF-8"?><p n="6"/>
\.
select id, body, body is document as is_document, body is not document as is_not from papers order by id;
select xmlagg(body order by id desc) from papers where id <> 3;
select xmlagg(body) from papers where false;
update papers set body = xmlelement(name wrapped, body) where id = 2 returning body;
create index on papers (body);
select * from papers order by body;
select count(distinct body) from papers;
select id, (xpath('//t/text()', body))[1]::text as first, xpath_exists('//t', body), xmlexists('//t' passing by ref body by ref) as is_there from papers where id < 6 and body is document order by id;
select xpath('//t', body) from papers where id = 2;
select p.id, x.* from papers p, xmltable('//t' passing p.body columns n for ordinality, whole xml path '.', t text path 'text()', up int path '../@n' default -1, missing text default 'gone') x order by 1, 2;
select * from xmltable(xmlnamespaces('u:1' as a), '/a:r/a:i' passing '<r xmlns="u:1"><i v="1">x</i><i>y</i></r>' columns v int path '@v', t text path '.');
select * from xmltable(xmlnamespaces('u:1' as a), '/a:r/a:i' passing '<r xmlns="u:1"><i v="1">x</i><i>y</i></r>' columns v int path '@v' not null);
select * from xmltable('/r/i' passing '<r><i><b>1</b><b>2</b></i></r>' columns b text path 'b');
select * from xmltable('/r/i' passing '<r><i><b>1</b><b>2</b></i></r>' columns b xml path 'b', c int path 'count(b)', d bool path 'count(b) = 2', e text path 'string(b)');
select * from xmltable('' passing '<r/>' columns b text);
select * from xmltable('/r' passing '<r/>' columns b text path '');
select * from xmltable('/r' passing '<r/>' columns b text, b int);
select * from xmltable('/r' passing '<r/>' columns b for ordinality, c for ordinality);
select * from xmltable(xmlnamespaces(default 'u:1'), '/r' passing '<r/>' columns b text);
select * from xmltable('/r' passing null columns b text);
select * from xmltable('/r' passing '<r/>' columns b text not null null);
select * from xmltable('/r' passing '<r/>' columns b text path 'a' path 'b');
select * from xmltable('/r' passing '<r/>' columns b text foo 'a');
select xmlelement(name a, xmlattributes(1 as b, 2 as b)), 1;
select xmlelement(name a, xmlattributes(1));
select xmlforest(1 + 1);
select xmlpi(name xml, 'a'), 1;
select xmlpi(name a, 'b?>'), 1;
select xmlpi(name a, null), xmlpi(name a), xmlpi(name a, '  b ');
select xmlcomment('a--b');
select xmlcomment('a-');
select xmlparse(content 5), xmlparse(content '  <a> </a> ' preserve whitespace), xmlparse(document ' <a/> ' strip whitespace);
select xmlconcat(5);
select xml_is_well_formed('<a>'), xml_is_well_formed('a'), xml_is_well_formed_document('a'), xml_is_well_formed_content('a');
set xml option document;
show xmloption;
select xml_is_well_formed('a'), 'a'::xml;
select xmlserialize(content '<a><b>1</b><c/></a>' as text indent), xmlserialize(document '<a><b>1</b><c/></a>' as varchar(4) no indent);
reset xmloption;
select xmlserialize(document 'a' as text);
select xmlserialize(content 'a <b><c/></b>' as text indent);
-- Tables as XML.
create schema shelf;
create domain shelf.score as numeric(4, 2);
create table shelf."Odd name" (a int, "b c" text, s shelf.score, dropped int, w timestamptz, x xml, y bytea, v varchar(3), t time[]);
alter table shelf."Odd name" drop dropped;
insert into shelf."Odd name" values (1, 'x < y', 2.5, '2024-01-02 03:04:05+00', '<z/>', '\x01', 'abc', '{01:02}');
insert into shelf."Odd name" default values;
create view shelf.vista as select 1 as one;
select table_to_xml('shelf."Odd name"', false, false, ''), table_to_xml('shelf."Odd name"', true, true, 'u:n');
select table_to_xmlschema('shelf."Odd name"', true, true, ''), query_to_xmlschema('select 1::int8 as a, 2.0::float4 as b, true as c, current_date as d;', false, false, 'u:n');
select schema_to_xml_and_xmlschema('shelf', true, false, 'u:n');
select schema_to_xml('nowhere', true, false, '');
select database_to_xml(false, true, '') is document as is_document, database_to_xmlschema(false, true, '') is document as is_schema;
select query_to_xml('select 1 as a, null as b', true, false, ''), query_to_xml_and_xmlschema('values (1)', true, true, '');
select query_to_xml('create table none ()', true, false, '');
begin;
declare c cursor for select n, n * 2 as twice from generate_series(1, 5) n;
select cursor_to_xml('c', 2, false, false, ''), cursor_to_xmlschema('c', false, false, '');
select cursor_to_xml('c', 1, false, true, '');
select cursor_to_xml('d', 1, false, true, '');
rollback;
