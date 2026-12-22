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
```

`DocumentText` and `PresentationText` read only the structures that hold text and check every offset, so use them for files
from an unknown source. Pass `limit` to stop after a number of UTF-16 code units. A file that needs a password throws
`OfficeFileError.encrypted`.
