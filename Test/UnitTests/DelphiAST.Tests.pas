unit DelphiAST.Tests;

{$IFDEF FPC}{$MODE DELPHI}{$ENDIF}

interface

procedure RunAllTests;

implementation

uses
  Classes, SysUtils, DelphiAST, DelphiAST.Classes, DelphiAST.Consts,
  DelphiAST.Writer, DelphiAST.TestFramework, DelphiAST.TestSupport
  {$IFNDEF FPC}, DelphiAST.Serialize.Binary{$ENDIF};

var
  SnippetPath: string;
  CurrentSnippet: string;

procedure TestCurrentSnippet;
var
  Root: TSyntaxNode;
begin
  Root := ParseFile(CurrentSnippet, SnippetPath);
  try
    AssertNotNil(Root, 'Parser returned no syntax tree');
    AssertNotNil(FindDescendant(Root, ntUnit), 'Snippet has no unit node');
  finally
    Root.Free;
  end;
end;

procedure RunSnippetTests;
var
  Search: TSearchRec;
  Code: Integer;
begin
  SnippetPath := ResolveSnippetPath;
  Code := FindFirst(IncludeTrailingPathDelimiter(SnippetPath) + '*.pas', faAnyFile, Search);
  if Code <> 0 then
    raise Exception.Create('No Pascal snippets found in ' + SnippetPath);
  try
    repeat
      if (Search.Attr and faDirectory) = 0 then
      begin
        CurrentSnippet := IncludeTrailingPathDelimiter(SnippetPath) + Search.Name;
        RunTest('Snippet.' + Search.Name, TestCurrentSnippet);
      end;
      Code := FindNext(Search);
    until Code <> 0;
  finally
    FindClose(Search);
  end;
end;

procedure TestUnitStructure;
var
  Root, UnitNode, IntfNode, ImplNode: TSyntaxNode;
begin
  Root := ParseSource('unit Example;' + sLineBreak +
    'interface uses SysUtils; implementation end.');
  try
    UnitNode := FindDescendant(Root, ntUnit);
    AssertNotNil(UnitNode);
    AssertEquals('Example', UnitNode.Attribute[anName], 'Unit name.');
    IntfNode := FindDescendant(UnitNode, ntInterface);
    ImplNode := FindDescendant(UnitNode, ntImplementation);
    AssertNotNil(IntfNode, 'Missing interface');
    AssertNotNil(ImplNode, 'Missing implementation');
    AssertNotNil(FindDescendant(IntfNode, ntUses), 'Missing uses clause');
  finally
    Root.Free;
  end;
end;

procedure TestMethodAndParameters;
var
  Root, MethodNode: TSyntaxNode;
begin
  Root := ParseSource('unit Example; interface ' +
    'function Sum(A, B: Integer): Integer; implementation ' +
    'function Sum(A, B: Integer): Integer; begin Result := A + B; end; end.');
  try
    MethodNode := FindDescendant(Root, ntMethod);
    AssertNotNil(MethodNode);
    AssertEquals('Sum', FindDescendant(MethodNode, ntName).Attribute[anName],
      'Method name.');
    AssertEquals(2, CountDescendants(MethodNode, ntParameter), 'Parameter count.');
    AssertNotNil(FindDescendant(MethodNode, ntReturnType), 'Missing return type');
    AssertNotNil(FindDescendant(Root, ntAssign), 'Missing assignment');
    AssertNotNil(FindDescendant(Root, ntAdd), 'Missing addition expression');
  finally
    Root.Free;
  end;
end;

procedure TestControlFlow;
var
  Root: TSyntaxNode;
begin
  Root := ParseSource('unit Example; interface implementation procedure Run; ' +
    'var I: Integer; begin for I := 1 to 3 do if I > 1 then while I > 0 do ' +
    'I := I - 1; end; end.');
  try
    AssertNotNil(FindDescendant(Root, ntFor), 'Missing for statement');
    AssertNotNil(FindDescendant(Root, ntIf), 'Missing if statement');
    AssertNotNil(FindDescendant(Root, ntWhile), 'Missing while statement');
  finally
    Root.Free;
  end;
end;

procedure TestExceptionHandling;
var
  Root: TSyntaxNode;
begin
  Root := ParseSource('unit Example; interface implementation procedure Run; ' +
    'begin try DoWork; except on E: Exception do Handle(E); end; end; end.');
  try
    AssertNotNil(FindDescendant(Root, ntTry), 'Missing try statement');
    AssertNotNil(FindDescendant(Root, ntExcept), 'Missing except block');
    AssertNotNil(FindDescendant(Root, ntExceptionHandler), 'Missing exception handler');
  finally
    Root.Free;
  end;
end;

procedure TestGenericRecordAndProperty;
var
  Root: TSyntaxNode;
begin
  Root := ParseSource('unit Example; interface type ' +
    'TBox<T: class> = class private FValue: T; public property Value: T read FValue; end; ' +
    'TPair = record Left, Right: Integer; end; implementation end.');
  try
    AssertNotNil(FindDescendant(Root, ntTypeParams), 'Missing generic parameters');
    AssertNotNil(FindDescendant(Root, ntClassConstraint), 'Missing class constraint');
    AssertNotNil(FindDescendant(Root, ntProperty), 'Missing property');
    AssertTrue(CountDescendants(Root, ntTypeDecl) >= 2, 'Missing type declarations');
  finally
    Root.Free;
  end;
end;

procedure TestLiteralsAndUnicode;
var
  Root: TSyntaxNode;
  Xml: string;
begin
  Root := ParseSource('unit Umlaut; interface const Greeting = ''Grüße & <Hallo>''; ' +
    'implementation end.');
  try
    AssertTrue(CountDescendants(Root, ntLiteral) > 0, 'Missing literal');
    Xml := TSyntaxTreeWriter.ToXML(Root, False, True);
    AssertContains('<?xml version="1.0"?>', Xml, 'Missing XML header.');
    AssertContains('&amp;', Xml, 'Ampersand was not encoded.');
    AssertContains('&lt;', Xml, 'Less-than sign was not encoded.');
  finally
    Root.Free;
  end;
end;

procedure TestSourcePositions;
var
  Root, UnitNode: TSyntaxNode;
begin
  Root := ParseSource('unit Positioned;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  try
    UnitNode := FindDescendant(Root, ntUnit);
    AssertTrue(UnitNode.Line > 0, 'Unit line must be positive');
    AssertTrue(UnitNode.Col > 0, 'Unit column must be positive');
    AssertTrue(TCompoundSyntaxNode(FindDescendant(Root, ntInterface)).EndLine >= 2,
      'Interface end position was not recorded');
  finally
    Root.Free;
  end;
end;

procedure TestConstantEndPosition;
var
  Root, ConstsNode, Node, Spanning, Single: TSyntaxNode;
begin
  Root := ParseSource('unit Consts;' + sLineBreak + 'interface' + sLineBreak + 'const' +
    sLineBreak + '  Spanning = ''first part '' +' + sLineBreak + '    ''second part'';' +
    sLineBreak + '  Single = 42;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  try
    ConstsNode := FindDescendant(Root, ntConstants);
    AssertNotNil(ConstsNode, 'No const section was produced');
    Spanning := nil;
    Single := nil;
    for Node in ConstsNode.ChildNodes do
      if Node.Typ = ntConstant then
        if Node.Line = 4 then
          Spanning := Node
        else if Node.Line = 6 then
          Single := Node;

    AssertNotNil(Spanning, 'No constant starting on line 4');
    AssertTrue(Spanning is TCompoundSyntaxNode,
      'Constant node must be compound so it can carry an end position');
    AssertEquals(5, TCompoundSyntaxNode(Spanning).EndLine,
      'A multi-line constant must reach the last line of its value');

    AssertNotNil(Single, 'No constant starting on line 6');
    AssertEquals(6, TCompoundSyntaxNode(Single).EndLine,
      'A single-line constant must end on its own line, not run on to what follows');
  finally
    Root.Free;
  end;
end;

procedure TestVariableEndPosition;
var
  Root, Node, Spanning, Single: TSyntaxNode;
begin
  Root := ParseSource('unit Vars;' + sLineBreak + 'interface' + sLineBreak + 'var' +
    sLineBreak + '  Spanning: array[0..1] of' + sLineBreak + '    Integer;' + sLineBreak +
    '  Single: Integer;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  try
    Spanning := nil;
    Single := nil;
    for Node in FindDescendant(Root, ntVariables).ChildNodes do
      if Node.Typ = ntVariable then
        if Node.Line = 4 then
          Spanning := Node
        else if Node.Line = 6 then
          Single := Node;

    AssertNotNil(Spanning, 'No variable starting on line 4');
    AssertTrue(Spanning is TCompoundSyntaxNode,
      'Variable node must be compound so it can carry an end position');
    AssertEquals(5, TCompoundSyntaxNode(Spanning).EndLine,
      'A variable whose declaration spans lines must reach its last line');

    AssertNotNil(Single, 'No variable starting on line 6');
    AssertEquals(6, TCompoundSyntaxNode(Single).EndLine,
      'A single-line variable must end on its own line, not run on to what follows');
  finally
    Root.Free;
  end;
end;

procedure TestAttributeOverwrite;
var
  Node: TSyntaxNode;
begin
  Node := TSyntaxNode.Create(ntMethod);
  try
    Node.SetAttribute(anName, 'First');
    Node.SetAttribute(anType, 'Kept');
    Node.SetAttribute(anName, 'Second');
    AssertEquals('Second', Node.GetAttribute(anName), 'Overwritten attribute.');
    AssertEquals('Kept', Node.GetAttribute(anType), 'Other attribute.');
    AssertEquals(2, Length(Node.Attributes), 'Overwriting must not add an entry.');
  finally
    Node.Free;
  end;
end;

procedure TestAttributeRemove;
var
  Node: TSyntaxNode;
begin
  Node := TSyntaxNode.Create(ntMethod);
  try
    Node.SetAttribute(anName, 'Name');
    Node.SetAttribute(anType, 'Type');
    Node.SetAttribute(anKind, 'Kind');
    Node.SetAttribute(anName, '');
    AssertFalse(Node.HasAttribute(anName), 'An empty value removes the attribute.');
    AssertEquals(2, Length(Node.Attributes), 'Removing must drop the entry.');
    AssertEquals('Type', Node.GetAttribute(anType), 'First remaining attribute.');
    AssertEquals('Kind', Node.GetAttribute(anKind), 'Second remaining attribute.');
    Node.SetAttribute(anName, 'Again');
    AssertEquals('Again', Node.GetAttribute(anName), 'A removed attribute can be set again.');
    AssertEquals(3, Length(Node.Attributes), 'Setting it again adds one entry.');
  finally
    Node.Free;
  end;
end;

procedure TestRepeatedCallingConvention;
var
  Root, IntfNode: TSyntaxNode;
begin
  Root := ParseSource('unit Example; interface ' +
    'procedure Same(A: Integer); stdcall; stdcall; external ''a.dll'' index 93; ' +
    'procedure Other; stdcall; cdecl; external ''a.dll''; implementation end.');
  try
    IntfNode := FindDescendant(Root, ntInterface);
    AssertNotNil(IntfNode, 'Missing interface');
    AssertEquals(2, CountDescendants(IntfNode, ntMethod), 'Method count.');
    AssertEquals('stdcall', IntfNode.ChildNodes[0].GetAttribute(anCallingConvention),
      'A repeated calling convention.');
    AssertEquals('cdecl', IntfNode.ChildNodes[1].GetAttribute(anCallingConvention),
      'The last of two calling conventions.');
  finally
    Root.Free;
  end;
end;

procedure TestUnicodeStringTypecast;
var
  Root, CallNode, Callee: TSyntaxNode;
begin
  Root := ParseSource('unit Example; interface implementation ' +
    'procedure Run(p: Pointer); var s: UnicodeString; begin s := UnicodeString(p^); end; end.');
  try
    CallNode := FindDescendant(Root, ntCall);
    AssertNotNil(CallNode, 'Missing call');
    Callee := CallNode.ChildNodes[0];
    AssertTrue(Callee.Typ = ntType, 'A UnicodeString typecast has a type as its callee.');
    AssertEquals('UnicodeString', Callee.GetAttribute(anName), 'Typecast type name.');
  finally
    Root.Free;
  end;
end;

procedure TestDirectiveBeforeUnit;
var
  Root: TSyntaxNode;
begin
  Root := ParseSource('{$WARN UNIT_PLATFORM OFF}' + sLineBreak + '{$D+}' + sLineBreak +
    'unit Example; interface implementation end.');
  try
    AssertNotNil(Root, 'Missing root');
    AssertTrue(Root.Typ = ntUnit, 'The root is the unit.');
    AssertTrue(Root.ChildNodes[0].Typ = ntCompilerDirective, 'First directive under the root.');
    AssertEquals('WARN', Root.ChildNodes[0].GetAttribute(anType), 'First directive, in source order.');
    AssertEquals(1, Root.ChildNodes[0].Line, 'First directive line.');
    AssertTrue(Root.ChildNodes[1].Typ = ntCompilerDirective, 'Second directive under the root.');
    AssertEquals('D', Root.ChildNodes[1].GetAttribute(anType), 'Second directive, in source order.');
    AssertNotNil(FindDescendant(Root, ntImplementation), 'The rest of the unit still parses.');
  finally
    Root.Free;
  end;
end;

procedure TestInvalidSyntax;
var
  Root: TSyntaxNode;
  Raised: Boolean;
begin
  Root := nil;
  Raised := False;
  try
    Root := ParseSource('unit Broken; interface implementation begin');
  except
    on ESyntaxTreeException do
      Raised := True;
  end;
  Root.Free;
  AssertTrue(Raised, 'Invalid syntax did not raise ESyntaxTreeException');
end;

procedure TestUnexpectedEndOfFilePosition;
var
  Root: TSyntaxNode;
  Raised: Boolean;
begin
  Root := nil;
  Raised := False;
  try
    Root := ParseSource('unit Broken;' + sLineBreak + 'interface' + sLineBreak +
      'implementation' + sLineBreak + 'procedure Run;' + sLineBreak + 'begin');
  except
    on E: ESyntaxTreeException do
    begin
      Raised := True;
      AssertEquals(5, E.Line, 'The end of file is on line 5.');
      AssertEquals(6, E.Col, 'The end of file is after the 5 characters of "begin".');
    end;
  end;
  Root.Free;
  AssertTrue(Raised, 'An unexpected end of file did not raise ESyntaxTreeException');
end;

procedure TestEmptySource;
var
  Root: TSyntaxNode;
  Raised: Boolean;
begin
  Root := nil;
  Raised := False;
  try
    Root := ParseSource('');
  except
    on ESyntaxTreeException do
      Raised := True;
  end;
  Root.Free;
  AssertTrue(Raised, 'An empty source did not raise ESyntaxTreeException');
end;

procedure TestLineSeq;
var
  Root: TSyntaxNode;
begin
  Root := ParseSource('unit Example;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  try
    AssertEquals(0, Root.LineSeq, 'The unit is on the first line.');
    AssertEquals(2, FindDescendant(Root, ntImplementation).LineSeq,
      'The implementation section is on the third line.');
  finally
    Root.Free;
  end;
end;

{$IFNDEF FPC}
const
  GreeterUnit = 'unit Greeter; interface const Greeting = ''%s''; implementation end.';

procedure TestSourceWithoutBomInMemoryStream;
var
  Root: TSyntaxNode;
begin
  Root := ParseBytes(TEncoding.UTF8.GetBytes('unit Plain; interface implementation end.'));
  try
    AssertTrue(Root.Typ = ntUnit, 'A source without a BOM parses.');
  finally
    Root.Free;
  end;
end;

procedure TestUtf8SourceWithoutBom;
const
  Greeting = 'caf' + #$E9 + ' ' + #$20AC;
var
  Root: TSyntaxNode;
begin
  Root := ParseBytes(TEncoding.UTF8.GetBytes(Format(GreeterUnit, [Greeting])));
  try
    AssertEquals(Greeting, TValuedSyntaxNode(FindDescendant(Root, ntLiteral)).Value,
      'UTF-8 without a BOM is read as UTF-8.');
  finally
    Root.Free;
  end;
end;

{$IFDEF MSWINDOWS}
procedure TestAnsiSourceWithoutBom;
const
  Greeting = 'caf' + #$E9;
var
  Root: TSyntaxNode;
  Expected: string;
begin
  Expected := TEncoding.ANSI.GetString(TEncoding.ANSI.GetBytes(Greeting));
  Root := ParseBytes(TEncoding.ANSI.GetBytes(Format(GreeterUnit, [Greeting])));
  try
    AssertEquals(Expected, TValuedSyntaxNode(FindDescendant(Root, ntLiteral)).Value,
      'A source that is not valid UTF-8 is read in the ANSI code page.');
  finally
    Root.Free;
  end;
end;
{$ENDIF}

procedure TestUtf8SourceWithBomOfBufferSize;
const
  Sizes: array[0..3] of Integer = (8190, 8191, 8192, 16384);
  Head = 'unit Padded; interface implementation {';
  Tail = '} end.';
var
  Size: Integer;
  Padding: string;
  Source: TBytes;
  Root: TSyntaxNode;
begin
  for Size in Sizes do
  begin
    Padding := StringOfChar('x', Size - Length(TEncoding.UTF8.GetPreamble) - Length(Head) - Length(Tail));
    Source := TEncoding.UTF8.GetPreamble + TEncoding.UTF8.GetBytes(Head + Padding + Tail);
    AssertEquals(Size, Length(Source), 'Source size.');
    Root := ParseBytes(Source);
    try
      AssertTrue(Root.Typ = ntUnit, Format('A UTF-8 source of %d bytes with a BOM parses.', [Size]));
    finally
      Root.Free;
    end;
  end;
end;

procedure TestReadErrorIsNotHidden;
var
  Source: TBytes;
  Root: TSyntaxNode;
  RaisedClass: string;
begin
  Source := TEncoding.UTF8.GetPreamble +
    TEncoding.UTF8.GetBytes('unit Broken; interface implementation end.');
  Source[10] := $FF;
  Root := nil;
  RaisedClass := '';
  try
    Root := ParseBytes(Source);
  except
    on E: Exception do
      RaisedClass := E.ClassName;
  end;
  Root.Free;
  AssertEquals('EEncodingError', RaisedClass, 'Invalid UTF-8 after a UTF-8 BOM.');
end;

procedure TestBinarySerializationRoundTrip;
var
  OriginalRoot, RestoredRoot: TSyntaxNode;
  Serializer: TBinarySerializer;
  Stream: TMemoryStream;
begin
  OriginalRoot := ParseSource('unit BinaryRoundTrip; interface implementation end.');
  RestoredRoot := nil;
  Serializer := TBinarySerializer.Create;
  Stream := TMemoryStream.Create;
  try
    AssertTrue(Serializer.Write(Stream, OriginalRoot), 'Binary write failed');
    Stream.Position := 0;
    AssertTrue(Serializer.Read(Stream, RestoredRoot), 'Binary read failed');
    AssertEquals(TSyntaxTreeWriter.ToXML(OriginalRoot, False, False),
      TSyntaxTreeWriter.ToXML(RestoredRoot, False, False), 'Round-trip tree.');
  finally
    Stream.Free;
    Serializer.Free;
    RestoredRoot.Free;
    OriginalRoot.Free;
  end;
end;
{$ENDIF}

procedure RunAllTests;
begin
  RunTest('AST.UnitStructure', TestUnitStructure);
  RunTest('AST.MethodAndParameters', TestMethodAndParameters);
  RunTest('AST.ControlFlow', TestControlFlow);
  RunTest('AST.ExceptionHandling', TestExceptionHandling);
  RunTest('AST.GenericRecordAndProperty', TestGenericRecordAndProperty);
  RunTest('Writer.LiteralsUnicodeAndXmlEscaping', TestLiteralsAndUnicode);
  RunTest('AST.SourcePositions', TestSourcePositions);
  RunTest('AST.ConstantEndPosition', TestConstantEndPosition);
  RunTest('AST.VariableEndPosition', TestVariableEndPosition);
  RunTest('Node.AttributeOverwrite', TestAttributeOverwrite);
  RunTest('Node.AttributeRemove', TestAttributeRemove);
  RunTest('AST.RepeatedCallingConvention', TestRepeatedCallingConvention);
  RunTest('AST.UnicodeStringTypecast', TestUnicodeStringTypecast);
  RunTest('AST.DirectiveBeforeUnit', TestDirectiveBeforeUnit);
  RunTest('Parser.InvalidSyntax', TestInvalidSyntax);
  RunTest('Parser.UnexpectedEndOfFilePosition', TestUnexpectedEndOfFilePosition);
  RunTest('Parser.EmptySource', TestEmptySource);
  RunTest('AST.LineSeq', TestLineSeq);
  {$IFNDEF FPC}
  RunTest('Parser.SourceWithoutBomInMemoryStream', TestSourceWithoutBomInMemoryStream);
  RunTest('Parser.Utf8SourceWithoutBom', TestUtf8SourceWithoutBom);
  {$IFDEF MSWINDOWS}
  RunTest('Parser.AnsiSourceWithoutBom', TestAnsiSourceWithoutBom);
  {$ENDIF}
  RunTest('Parser.Utf8SourceWithBomOfBufferSize', TestUtf8SourceWithBomOfBufferSize);
  RunTest('Parser.ReadErrorIsNotHidden', TestReadErrorIsNotHidden);
  RunTest('Serialization.BinaryRoundTrip', TestBinarySerializationRoundTrip);
  {$ENDIF}
  RunSnippetTests;
end;

end.
