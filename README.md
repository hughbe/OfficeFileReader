# OfficeFileReader

# MsgReader

Swift definitions for structures, enumerations and functions defined in  [MS-DOC](https://learn.microsoft.com/en-us/openspecs/office_file_formats/ms-doc/) and  [MS-PPT](https://learn.microsoft.com/en-us/openspecs/office_file_formats/ms-ppt/).

## Example Usage

Add the following line to your project's SwiftPM dependencies:
```swift
.package(url: "https://github.com/hughbe/OfficeFileReader", from: "1.0.0"),
```

To read .doc files:

```swift
import OfficeFileReader

let data = Data(contentsOfFile: "<path-to-file>.doc")!
let file = try DocFile(data: data)
print(file)
```

To read .ppt files:

```swift
import OfficeFileReader

let data = Data(contentsOfFile: "<path-to-file>.ppt")!
let file = try PptFile(data: data)
print(file)
```

To read only the text of a file, without its formatting:

```swift
import OfficeFileReader

let document = try DocumentText(data: docData)
print(document.text)

let presentation = try PresentationText(data: pptData)
for slide in presentation.slides {
    print(slide.text, slide.notes)
}

let workbook = try SpreadsheetText(data: xlsData, limit: 1_000_000)
for sheet in workbook.sheets {
    print(sheet.name, sheet.cells, sheet.comments)
}
```

`DocumentText`, `PresentationText` and `SpreadsheetText` read only the structures that hold text and check every offset, so use
them for files from an unknown source. Pass `limit` to stop after a number of UTF-16 code units. A file that needs a password
throws `OfficeFileError.encrypted`.

`SpreadsheetText` reads workbooks from Excel 5.0 to Excel 2003. It gives numbers without their cell formats, except
that dates and times are written with the year first, such as `2026-12-22 14:30`. `SpreadsheetNumberFormat` does that conversion,
and also works for the format codes in `.xlsx` files.
