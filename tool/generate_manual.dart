import 'dart:io';
import 'package:archive/archive.dart';

void main() async {
  final markdownFile = File('docs/manual_guide.md');
  final markdownContent = await markdownFile.readAsString();

  final docxBytes = buildDocxFromMarkdown(markdownContent);

  final outputFile = File('docs/Akesa_Manual_Guide.docx');
  await outputFile.writeAsBytes(docxBytes);
  print('✅ Manual guide Word (.docx) berhasil dibuat di: ${outputFile.path}');
}

List<int> buildDocxFromMarkdown(String markdown) {
  final archive = Archive();

  // 1. [Content_Types].xml
  final contentTypesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
</Types>''';
  archive.addFile(ArchiveFile('[Content_Types].xml', contentTypesXml.length, contentTypesXml.codeUnits));

  // 2. _rels/.rels
  final relsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';
  archive.addFile(ArchiveFile('_rels/.rels', relsXml.length, relsXml.codeUnits));

  // 3. word/_rels/document.xml.rels
  final docRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>''';
  archive.addFile(ArchiveFile('word/_rels/document.xml.rels', docRelsXml.length, docRelsXml.codeUnits));

  // 4. word/styles.xml
  final stylesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:docDefaults>
    <w:rPrDefault>
      <w:rPr>
        <w:rFonts w:ascii="Segoe UI" w:hAnsi="Segoe UI" w:cs="Segoe UI"/>
        <w:sz w:val="22"/> <!-- 11 pt -->
        <w:color w:val="294529"/>
      </w:rPr>
    </w:rPrDefault>
  </w:docDefaults>
</w:styles>''';
  archive.addFile(ArchiveFile('word/styles.xml', stylesXml.length, stylesXml.codeUnits));

  // 5. Build word/document.xml from markdown
  final bodyXml = convertMarkdownToWordXml(markdown);
  final documentXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
$bodyXml
  </w:body>
</w:document>''';
  archive.addFile(ArchiveFile('word/document.xml', documentXml.length, documentXml.codeUnits));

  final encoder = ZipEncoder();
  return encoder.encode(archive)!;
}

String convertMarkdownToWordXml(String markdown) {
  final sb = StringBuffer();
  final lines = markdown.split('\n');

  bool inCodeBlock = false;
  final codeBuffer = StringBuffer();
  
  bool inTable = false;
  final tableRows = <List<String>>[];

  for (int i = 0; i < lines.length; i++) {
    final line = lines[i];
    final trimmed = line.trim();

    // Code block
    if (trimmed.startsWith('```')) {
      if (!inCodeBlock) {
        inCodeBlock = true;
        codeBuffer.clear();
      } else {
        inCodeBlock = false;
        sb.write(_buildCodeBlockXml(codeBuffer.toString()));
      }
      continue;
    }

    if (inCodeBlock) {
      codeBuffer.writeln(line);
      continue;
    }

    // Table
    if (trimmed.startsWith('|') && trimmed.endsWith('|')) {
      if (!inTable) {
        inTable = true;
        tableRows.clear();
      }
      final cells = trimmed
          .split('|')
          .where((c) => c.isNotEmpty)
          .map((c) => c.trim())
          .toList();
      tableRows.add(cells);
      continue;
    } else if (inTable) {
      if (tableRows.isNotEmpty) {
        sb.write(_buildTableXml(tableRows));
        tableRows.clear();
      }
      inTable = false;
    }

    if (trimmed.isEmpty) {
      continue;
    }

    // Headings
    if (trimmed.startsWith('# ')) {
      sb.write(_buildHeadingXml(trimmed.substring(2), 1));
      continue;
    }
    if (trimmed.startsWith('## ')) {
      sb.write(_buildHeadingXml(trimmed.substring(3), 2));
      continue;
    }
    if (trimmed.startsWith('### ')) {
      sb.write(_buildHeadingXml(trimmed.substring(4), 3));
      continue;
    }
    if (trimmed.startsWith('#### ')) {
      sb.write(_buildHeadingXml(trimmed.substring(5), 4));
      continue;
    }

    // Horizontal Rule
    if (trimmed == '---' || trimmed == '***') {
      sb.write('''
    <w:p>
      <w:pPr>
        <w:pBdr>
          <w:bottom w:val="single" w:sz="6" w:space="1" w:color="CCCCCC"/>
        </w:pBdr>
      </w:pPr>
    </w:p>''');
      continue;
    }

    // Bullet list
    if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
      sb.write(_buildBulletXml(trimmed.substring(2)));
      continue;
    }

    // Numbered list
    if (RegExp(r'^\d+\.\s').hasMatch(trimmed)) {
      final text = trimmed.replaceFirst(RegExp(r'^\d+\.\s'), '');
      final matchNum = RegExp(r'^(\d+)\.').firstMatch(trimmed);
      final numStr = matchNum != null ? matchNum.group(1)! : '1';
      sb.write(_buildNumberedXml(text, numStr));
      continue;
    }

    // Paragraph biasa
    sb.write(_buildParagraphXml(line));
  }

  if (inTable && tableRows.isNotEmpty) {
    sb.write(_buildTableXml(tableRows));
  }

  return sb.toString();
}

String _buildHeadingXml(String text, int level) {
  final sizes = {1: '36', 2: '28', 3: '24', 4: '22'};
  final colors = {1: '185C22', 2: '4D8F00', 3: '294529', 4: '444444'};

  final size = sizes[level] ?? '24';
  final color = colors[level] ?? '185C22';

  return '''
    <w:p>
      <w:pPr>
        <w:spacing w:before="240" w:after="120"/>
      </w:pPr>
      <w:r>
        <w:rPr>
          <w:b/>
          <w:sz w:val="$size"/>
          <w:color w:val="$color"/>
        </w:rPr>
        <w:t xml:space="preserve">${_escapeXml(text)}</w:t>
      </w:r>
    </w:p>''';
}

String _buildParagraphXml(String text) {
  final runsXml = _buildInlineRunsXml(text);
  return '''
    <w:p>
      <w:pPr>
        <w:spacing w:before="40" w:after="80"/>
      </w:pPr>
$runsXml
    </w:p>''';
}

String _buildBulletXml(String text) {
  final runsXml = _buildInlineRunsXml(text);
  return '''
    <w:p>
      <w:pPr>
        <w:ind w:left="360"/>
        <w:spacing w:before="20" w:after="40"/>
      </w:pPr>
      <w:r>
        <w:rPr><w:b/><w:color w:val="4D8F00"/></w:rPr>
        <w:t>• </w:t>
      </w:r>
$runsXml
    </w:p>''';
}

String _buildNumberedXml(String text, String numStr) {
  final runsXml = _buildInlineRunsXml(text);
  return '''
    <w:p>
      <w:pPr>
        <w:ind w:left="360"/>
        <w:spacing w:before="20" w:after="40"/>
      </w:pPr>
      <w:r>
        <w:rPr><w:b/><w:color w:val="185C22"/></w:rPr>
        <w:t>$numStr. </w:t>
      </w:r>
$runsXml
    </w:p>''';
}

String _buildCodeBlockXml(String text) {
  final lines = text.trimRight().split('\n');
  final sb = StringBuffer();
  for (final line in lines) {
    sb.writeln('''
    <w:p>
      <w:pPr>
        <w:shd w:val="clear" w:color="auto" w:fill="F4F7F4"/>
        <w:spacing w:before="0" w:after="0"/>
        <w:ind w:left="240"/>
      </w:pPr>
      <w:r>
        <w:rPr>
          <w:rFonts w:ascii="Consolas" w:hAnsi="Consolas"/>
          <w:sz w:val="18"/> <!-- 9 pt -->
          <w:color w:val="222222"/>
        </w:rPr>
        <w:t xml:space="preserve">${_escapeXml(line)}</w:t>
      </w:r>
    </w:p>''');
  }
  return sb.toString();
}

String _buildTableXml(List<List<String>> rows) {
  if (rows.isEmpty) return '';

  final sb = StringBuffer();
  sb.writeln('''
    <w:tbl>
      <w:tblPr>
        <w:tblW w:w="0" w:type="auto"/>
        <w:tblBorders>
          <w:top w:val="single" w:sz="4" w:space="0" w:color="CFDBCF"/>
          <w:left w:val="single" w:sz="4" w:space="0" w:color="CFDBCF"/>
          <w:bottom w:val="single" w:sz="4" w:space="0" w:color="CFDBCF"/>
          <w:right w:val="single" w:sz="4" w:space="0" w:color="CFDBCF"/>
          <w:insideH w:val="single" w:sz="4" w:space="0" w:color="CFDBCF"/>
          <w:insideV w:val="single" w:sz="4" w:space="0" w:color="CFDBCF"/>
        </w:tblBorders>
      </w:tblPr>''');

  // Skip delimiter row like |---|---|
  final filteredRows = rows.where((r) => !r.every((cell) => RegExp(r'^-+$').hasMatch(cell))).toList();

  for (int r = 0; r < filteredRows.length; r++) {
    sb.writeln('      <w:tr>');
    final row = filteredRows[r];
    final isHeader = r == 0;

    for (final cellText in row) {
      final shd = isHeader
          ? '<w:shd w:val="clear" w:color="auto" w:fill="185C22"/>'
          : (r % 2 == 0 ? '<w:shd w:val="clear" w:color="auto" w:fill="F4F7F4"/>' : '');

      final textXml = _buildInlineRunsXml(cellText, forceWhite: isHeader);

      sb.writeln('''
        <w:tc>
          <w:tcPr>
            $shd
            <w:tcMar>
              <w:top w:w="100" w:type="dxa"/>
              <w:bottom w:w="100" w:type="dxa"/>
              <w:left w:w="150" w:type="dxa"/>
              <w:right w:w="150" w:type="dxa"/>
            </w:tcMar>
          </w:tcPr>
          <w:p>
            <w:pPr>
              <w:spacing w:before="40" w:after="40"/>
            </w:pPr>
            $textXml
          </w:p>
        </w:tc>''');
    }
    sb.writeln('      </w:tr>');
  }

  sb.writeln('    </w:tbl>');
  return sb.toString();
}

String _buildInlineRunsXml(String text, {bool forceWhite = false}) {
  final sb = StringBuffer();
  
  // Parse inline tags: **bold**, *italic*, `code`
  final regExp = RegExp(r'(\*\*.+?\*\*|(?<!\*)\*.+?\*(?!\*)|`.+?`)');
  int lastMatchEnd = 0;

  for (final match in regExp.allMatches(text)) {
    if (match.start > lastMatchEnd) {
      final normalText = text.substring(lastMatchEnd, match.start);
      sb.write(_buildRun(normalText, forceWhite: forceWhite));
    }

    final matched = match.group(0)!;
    if (matched.startsWith('**') && matched.endsWith('**')) {
      final inner = matched.substring(2, matched.length - 2);
      sb.write(_buildRun(inner, isBold: true, forceWhite: forceWhite));
    } else if (matched.startsWith('*') && matched.endsWith('*')) {
      final inner = matched.substring(1, matched.length - 1);
      sb.write(_buildRun(inner, isItalic: true, forceWhite: forceWhite));
    } else if (matched.startsWith('`') && matched.endsWith('`')) {
      final inner = matched.substring(1, matched.length - 1);
      sb.write(_buildRun(inner, isCode: true, forceWhite: forceWhite));
    }

    lastMatchEnd = match.end;
  }

  if (lastMatchEnd < text.length) {
    final remaining = text.substring(lastMatchEnd);
    sb.write(_buildRun(remaining, forceWhite: forceWhite));
  }

  return sb.toString();
}

String _buildRun(
  String text, {
  bool isBold = false,
  bool isItalic = false,
  bool isCode = false,
  bool forceWhite = false,
}) {
  final boldXml = isBold || forceWhite ? '<w:b/>' : '';
  final italicXml = isItalic ? '<w:i/>' : '';
  final fontXml = isCode
      ? '<w:rFonts w:ascii="Consolas" w:hAnsi="Consolas"/><w:color w:val="A31515"/>'
      : (forceWhite ? '<w:color w:val="FFFFFF"/>' : '');

  return '''
      <w:r>
        <w:rPr>
          $boldXml
          $italicXml
          $fontXml
        </w:rPr>
        <w:t xml:space="preserve">${_escapeXml(text)}</w:t>
      </w:r>''';
}

String _escapeXml(String input) {
  return input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}