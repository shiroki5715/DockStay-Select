struct TestFailure: Error, CustomStringConvertible {
    let description: String
}

struct TestRunner {
    private(set) var count = 0

    mutating func expect(
        _ condition: @autoclosure () -> Bool,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        count += 1
        guard condition() else {
            throw TestFailure(description: "\(file):\(line): \(message)")
        }
    }
}
