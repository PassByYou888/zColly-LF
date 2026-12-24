unit Colly.Json;
{ ============================================================================
  Colly.Json - the only place in the zColly-LF Pascal bridge that touches JSON
  internals (non-mutating lookups, fresh-root parsing, UTF-8 bytes on wire).
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  Colly.Types;

function CollyParseBytes(const buff: TBytes): TZ_JsonObject;
function CollyParseText(const s: TPascalString): TZ_JsonObject;
function CollyJsonBytes(root: TZ_JsonObject): TBytes;

function CollyGetS(root: TZ_JsonObject; const Name: string): TPascalString; overload;
function CollyGetS(root: TZ_JsonObject; const Name: string; const Def: TPascalString): TPascalString; overload;
function CollyGetF(root: TZ_JsonObject; const Name: string; Def: Double = 0): Double;
function CollyGetI(root: TZ_JsonObject; const Name: string; Def: Integer = 0): Integer;
function CollyGetI64(root: TZ_JsonObject; const Name: string; Def: Int64 = 0): Int64;
function CollyGetB(root: TZ_JsonObject; const Name: string; Def: Boolean = False): Boolean;

function CollyObj(root: TZ_JsonObject; const Name: string): TZ_JsonObject;
function CollyArr(root: TZ_JsonObject; const Name: string): TZ_JsonArray;
function CollyJsonArrayText(arr: TZ_JsonArray): TPascalString;

function CollyNewObject: TZ_JsonObject;
procedure CollySetS(root: TZ_JsonObject; const Name: string; const Value: TPascalString); overload;
procedure CollySetS(root: TZ_JsonObject; const Name: string; const Value: string); overload;
procedure CollySetI(root: TZ_JsonObject; const Name: string; Value: Integer);
procedure CollySetB(root: TZ_JsonObject; const Name: string; Value: Boolean);
procedure CollySetF(root: TZ_JsonObject; const Name: string; Value: Double);

implementation

function CollyParseBytes(const buff: TBytes): TZ_JsonObject;
begin
  Result := nil;
  if Length(buff) = 0 then
    Exit;
  Result := TZ_JsonObject.Create;
  try
    Result.Parae(buff);
    if Result.Count < 0 then
      FreeAndNil(Result);
  except
    FreeAndNil(Result);
  end;
end;

function CollyParseText(const s: TPascalString): TZ_JsonObject;
begin
  Result := CollyParseBytes(s.Bytes);
end;

function CollyJsonBytes(root: TZ_JsonObject): TBytes;
var
  js: TZ_JsonString;
begin
  Result := nil;
  if root = nil then
    Exit;
  js := root.ToJSONString(False);
  Result := js.Bytes;
end;

function CollyGetS(root: TZ_JsonObject; const Name: string): TPascalString;
begin
  Result := CollyGetS(root, Name, '');
end;

function CollyGetS(root: TZ_JsonObject; const Name: string; const Def: TPascalString): TPascalString;
begin
  Result := Def;
  if (root <> nil) and root.Exists(Name) then
    try
      Result := TPascalString(root.S[Name]);
    except
      Result := Def;
    end;
end;

function CollyGetF(root: TZ_JsonObject; const Name: string; Def: Double): Double;
begin
  Result := Def;
  if (root <> nil) and root.Exists(Name) then
    try
      Result := root.F[Name];
    except
      Result := Def;
    end;
end;

function CollyGetI(root: TZ_JsonObject; const Name: string; Def: Integer): Integer;
begin
  Result := Def;
  if (root <> nil) and root.Exists(Name) then
    try
      Result := root.I[Name];
    except
      Result := Def;
    end;
end;

function CollyGetI64(root: TZ_JsonObject; const Name: string; Def: Int64): Int64;
begin
  Result := Def;
  if (root <> nil) and root.Exists(Name) then
    try
      Result := root.L[Name];
    except
      Result := Def;
    end;
end;

function CollyGetB(root: TZ_JsonObject; const Name: string; Def: Boolean): Boolean;
begin
  Result := Def;
  if (root <> nil) and root.Exists(Name) then
    try
      Result := root.B[Name];
    except
      Result := Def;
    end;
end;

function CollyObj(root: TZ_JsonObject; const Name: string): TZ_JsonObject;
begin
  Result := nil;
  if (root = nil) or (not root.Exists(Name)) then
    Exit;
  try
    Result := root.O[Name];
  except
    Result := nil;
  end;
end;

function CollyArr(root: TZ_JsonObject; const Name: string): TZ_JsonArray;
begin
  Result := nil;
  if (root = nil) or (not root.Exists(Name)) then
    Exit;
  try
    Result := root.A[Name];
  except
    Result := nil;
  end;
end;

function CollyJsonArrayText(arr: TZ_JsonArray): TPascalString;
var
  i: Integer;
  item: TZ_JsonObject;
  s: string;
begin
  Result := '';
  if arr = nil then
    Exit;
  s := '[';
  for i := 0 to arr.Count - 1 do
    begin
      item := arr.O[i];
      if i > 0 then
        s := s + ',';
      if item <> nil then
        s := s + item.ToJSONString(False).Text
      else
        s := s + 'null';
    end;
  s := s + ']';
  Result := TPascalString(s);
end;

function CollyNewObject: TZ_JsonObject;
begin
  Result := TZ_JsonObject.Create;
end;

procedure CollySetS(root: TZ_JsonObject; const Name: string; const Value: TPascalString);
begin
  if root <> nil then
    root.S[Name] := Value.Text;
end;

procedure CollySetS(root: TZ_JsonObject; const Name: string; const Value: string);
begin
  if root <> nil then
    root.S[Name] := Value;
end;

procedure CollySetI(root: TZ_JsonObject; const Name: string; Value: Integer);
begin
  if root <> nil then
    root.I[Name] := Value;
end;

procedure CollySetB(root: TZ_JsonObject; const Name: string; Value: Boolean);
begin
  if root <> nil then
    root.B[Name] := Value;
end;

procedure CollySetF(root: TZ_JsonObject; const Name: string; Value: Double);
begin
  if root <> nil then
    root.F[Name] := Value;
end;

end.

