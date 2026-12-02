# Network to Storage

A typical data flow in a Fusion app is: a `RESTBuilder` request returns a `Codable` value, `store` or `map` saves that value under a key, and the bindings of that key update the UI. The request runs on a background queue, the save goes through the storage layer, and the UI is updated on the main queue. Keep each step in its own place: the builder owns the HTTP call, the `DataManageable` type owns the key and backend, and the view observes the key.

```text
RESTBuilder<T>.execute(...)           background queue (URLSession)
        |
        v
decode JSON into T                    JSONDecoder.standard
        |
        v
store(key) / map(key) handler
        |
        +--> set(value, forKey:) ---> InMemoryCache ---> persistence (async or sync)
        |                                  |
        |                                  +--> bindings for key
        |                                         closures: asyncMain
        |                                         streams: yield
        v
completion (map wraps it with asyncResponse)    main queue
```

## RESTBuilder lifecycle

1. **Create.** `RESTBuilder<T>(url:method:)` stores only a URL string and an `HTTPMethod`. It does not parse the URL or open a connection, so creating one is cheap and it can be kept and shared.
2. **Execute.** `execute(body:headers:then:)` or the async `execute(body:headers:)` runs the request. The URL is parsed here. `Data` bodies are sent unchanged. Any other `Encodable` body is encoded with `JSONEncoder.standard`.
3. **Place the body.** For `GET`, a JSON object becomes URL query items. For other methods, the JSON becomes `httpBody`. `Data.dataToAppend` is merged once into the next request that carries a JSON object.
4. **Headers.** The `headers` argument replaces the request's header fields completely. The builder adds no `Content-Type`, so pass it yourself when you send JSON.
5. **Response.** A status in `200..<400` is decoded with `JSONDecoder.standard` into `T`. Any other status fails with `RESTError.unkown(Data?)`, which carries the response body.

## store and map

`map(_:nonDestructive:to:)` returns a `Response<T>` handler to pass as the completion. On success it calls `set(_:forKey:)`. On failure, the default `nonDestructive: true` keeps the old value. The completion is then delivered on the main queue through `asyncResponse`.

`store(_:nonDestructive:_:)` is the async form. It awaits the operation, calls `set` when it succeeds, and rethrows the error. When the operation throws, the old value is kept by default, or cleared when `nonDestructive` is `false`.

## Example

```swift
import Fusion

struct User: Codable {
    let id: Int
    let name: String
}

struct NewUser: Codable {
    let name: String
}

enum Profile: DataManageable {
    typealias Storage = FileManager

    enum Key: String {
        case user
    }
}

let meEndpoint = RESTBuilder<User>(url: "https://api.example.com/me")

func refreshProfile() async throws -> User {
    try await Profile.store(.user) {
        let (user, _) = try await meEndpoint.execute()
        return user
    }
}

func refreshProfileWithCompletion() {
    let handler: Response<User> = Profile.map(.user)
    meEndpoint.execute(then: handler)
}

func createUser(named name: String) async throws -> User {
    let builder = RESTBuilder<User>(url: "https://api.example.com/users", method: .post)
    let (user, _) = try await builder.execute(
        body: NewUser(name: name),
        headers: ["Content-Type": "application/json"]
    )
    return user
}
```

Bind the UI to the stored value:

```swift
Profile.bind(key: .user, cancellable: self) { [weak self] (user: User?) in
    self?.render(user)
}
```

## Complexity and cost

- `RESTBuilder.init` is O(1). It stores two properties.
- `execute` is O(b + r), where b is the request body size and r is the response body size. The request body is encoded and the response is decoded once each.
- `map` is O(1) plus the cost of `set`. `store` is O(1) plus the cost of the operation and of `set`.
- `asyncResponse` is O(1) per result. It schedules one block on the main queue.
- The baseline has no end-to-end benchmark for `RESTBuilder`, so no request timing is quoted here.
- The local storage step after a response is the same as any other write. File storage write measures 3,249 ns on macOS and 3,412 ns on iOS in the baseline, and reads through `InMemoryCache` are served from memory.

## Common mistakes

- Sending a JSON body without a `Content-Type` header. The headers argument replaces all fields, and the builder adds none.
- Passing `headers` that drop a field you still need, because headers replace the whole set.
- Updating UI directly inside the `then:` closure of `execute`. The closure runs on a background queue. Wrap it with `map` or `asyncResponse`, or use `store`, which triggers bindings for you.
- Using `map(_:nonDestructive: false)` for a flaky endpoint. A failed request clears the stored value.
- Expecting `Data.dataToAppend` to be sent with every request. It is merged once, into the next request that carries a JSON object, and then cleared.
- Calling `Data.dataToAppend` setters from several places and expecting each request to get its own values. They share one pending value.
- Creating a new `RESTBuilder` per call. This is fine for a one-off, but a shared builder is only correct when its URL and method are the same for every use.

## See also

- <doc:BindingsCombineAsync>
- <doc:StorageArchitecture>
- <doc:ChoosingStorage>
- ``RESTBuilder``
- ``RESTBuilder/execute(body:headers:then:)``
- ``RESTError``
- `Data.dataToAppend`
- ``DataManageable/map(_:nonDestructive:to:)``
- ``DataManageable/store(_:nonDestructive:_:)``
