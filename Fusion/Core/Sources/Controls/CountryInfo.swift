//
//  Created by Diney Bomfim on 7/11/24.
//

import Foundation

// MARK: - Definitions -

private typealias Countries = [String: CountryData]

private struct CountryData: Codable {

	enum CodingKeys: String, CodingKey {
		case isoCode3 = "i3"
		case phoneCode = "p"
		case languages = "l"
		case rank = "r"
	}
	
	let isoCode3: String?
	let phoneCode: String?
	let languages: [String]?
	let rank: Int?
}

private struct CountryStorage: DataManageable {
	
	typealias Storage = FileManager
	
	enum Key: String, CaseIterable {
		case all
		case phoneCodeLookup
		case languageLookup
		case iso3Lookup
	}
	
	@Stored(CountryStorage.self, key: .all)
	static var all: Countries?
	
	@Stored(CountryStorage.self, key: .phoneCodeLookup)
	static var phoneCodeLookup: [String: String]?
	
	@Stored(CountryStorage.self, key: .languageLookup)
	static var languageLookup: [String: String]?
	
	@Stored(CountryStorage.self, key: .iso3Lookup)
	static var iso3Lookup: [String: String]?
}

private extension Result where Success == Countries {
	
	func processAndOptimize() -> Self {
		guard let countries = try? get() else { return self }
		let rank = { (iso2: String) in countries[iso2]?.rank ?? Int.max }
		CountryStorage.phoneCodeLookup = countries.reduce(into: [:]) { r, p in if let phone = p.value.phoneCode { r[phone] = r[phone].map { rank(p.key) < rank($0) ? p.key : $0 } ?? p.key } }
		CountryStorage.languageLookup = countries.reduce(into: [:]) { r, p in p.value.languages?.forEach { let c = $0.lowercased(); r[c] = r[c].map { rank(p.key) < rank($0) ? p.key : $0 } ?? p.key } }
		CountryStorage.iso3Lookup = countries.reduce(into: [:]) { r, p in if let i3 = p.value.isoCode3 { r[i3] = r[i3].map { rank(p.key) < rank($0) ? p.key : $0 } ?? p.key } }
		return self
	}
}

/// Helpers that turn strings into ``CountryInfo`` values and localized language names.
public extension String {
	
	/// Returns a `CountryInfo` instance initialized with the string as the ISO country code.
	/// The string should be a valid ISO 3166-1 alpha-2 (2 letters) or alpha-3 (3 letters) country code.
	var countryInfoAsCode: CountryInfo { .init(code: self) }
	
	/// Returns a `CountryInfo` instance initialized with the string as the ISO language code.
	var countryInfoAsLanguage: CountryInfo { .init(languageCode: self) }
	
	/// Returns the language's name localized on its own locale.
	var languageName: String { Locale(identifier: self).localizedString(forLanguageCode: self)?.capitalized ?? "" }
}

/// Locale helpers for currency, language names, and the list of available countries.
public extension Locale {
	
	/// Returns the ISO currency code of this locale, such as `"USD"`, or an empty string when the locale has no currency.
	var currencyIdentifier: String { currency?.identifier ?? "" }
	
	/// Returns the name of this locale's language, localized in this locale and capitalized.
	///
	/// Example: for `Locale(identifier: "en_US")`, the result is `"English"`.
	var languageName: String { localizedString(forLanguageCode: languageCodeISO2)?.capitalized ?? "" }
	
	/// Returns the name of this locale's currency, localized in this locale.
	///
	/// Returns an empty string when the locale has no currency.
	var currencyName: String { localizedString(forCurrencyCode: currencyIdentifier) ?? "" }
	
	/// Returns the currency's name and its code in the format "Currency Name (CODE)".
	/// Example: "US Dollar (USD)"
	var currencyNameAndCode: String { "\(currencyName) (\(currencyIdentifier.uppercased()))" }
	
	/// Returns every ISO country that has a non-empty name, sorted by name.
	///
	/// The list covers ISO regions that have no subregions. It is built once, on first access, and each name is localized in `Locale.preferredLocale` at that time. Changing the locale later does not rebuild the list.
	///
	/// - Complexity: O(r log r), where r is the number of ISO regions. The cost is paid once, on first access.
	static let availableCountries: [CountryInfo] = {
		Locale.Region.isoRegions.filter(\.subRegions.isEmpty).map(\.identifier).map(\.countryInfoAsCode).filter(\.name.isEmpty == false).sorted()
	}()
}

// MARK: - Type -

/// Provides the ISO codes, localized name, phone calling code, language, rank, and flag data for a country.
///
/// Use `CountryInfo` to build country pickers, phone-number prefixes, and flag labels from ISO data instead of a hard-coded list. Create it from a 2-letter or 3-letter ISO code, a phone calling code, or a language code. The offline tables that resolve these inputs are loaded by ``prefetchData(completion:)``. Before they load, the initializer still uses the code you pass, but `isoCode3` is empty and `rank` is `999`.
///
/// ```text
/// CountryInfo(code:languageCode:phoneCode:locale:)
///   │
///   ├── code has 2 letters ─────────────► isoCode2 = code
///   ├── code has 3 letters ─────────────► iso3Lookup ──► isoCode2
///   ├── phoneCode is not empty ─────────► phoneCodeLookup ──► isoCode2
///   ├── languageCode is set ────────────► region of languageCode, else languageLookup
///   └── otherwise ──────────────────────► locale.regionCodeISO2
///   │
///   ▼
/// data = CountryStorage.all[isoCode2]  ──► isoCode3, phoneCode, languages, rank
/// name = locale.localizedString(forRegionCode: isoCode2)
/// ```
///
/// ## Usage
///
/// ```swift
/// CountryInfo.prefetchData {
///     print("Country data is ready")
/// }
///
/// let unitedStates = CountryInfo(code: "US")
/// print(unitedStates.flagAndName)
/// print(unitedStates.phoneCodeFormatted)
///
/// let emirates = CountryInfo(phoneCode: "971", locale: Locale(identifier: "ar_AE"))
/// let pickerItems = [CountryInfo].allCountries
/// ```
///
/// ## Behind the scenes
///
/// 1. ``prefetchData(completion:)`` stores one table keyed by ISO alpha-2 code. It also builds three reverse lookups: alpha-3 code, phone code, and language code. When several countries share a key, the lookup keeps the one with the lowest rank.
/// 2. ``init(code:languageCode:phoneCode:locale:)`` takes the first input that matches, following the diagram above, and then reads one dictionary entry for the remaining fields.
/// 3. ``flag`` converts each letter of ``isoCode2`` to a regional indicator symbol by adding 127397 to its ASCII value.
/// 4. ``name`` is localized once, when the instance is created, with `Locale.localizedString(forRegionCode:)`.
///
/// ## Thread safety
///
/// The lookup tables are stored with `@Stored` through ``DataManageable``. That type guards its in-memory cache with locks, so creating a `CountryInfo` from any thread is safe. ``prefetchData(completion:)`` writes through the same locks. A read that runs during a download can still see the previous table or none, so check the fields you need before you rely on them.
///
/// ## Performance
///
/// No baseline row measures `CountryInfo` directly. A cache hit in ``DataManageable`` costs one lock and one dictionary lookup. A present key read after a cache flush takes 16.7 µs on macOS and 38.5 µs on iOS (`testPresentKeyColdReads`), so create countries once and reuse them instead of creating them in every view update.
///
/// - Complexity: The initializer is O(1) on average for the lookups, plus the cost of ``name``. ``prefetchData(completion:)`` processes the table in O(c + l) time, where c is the number of countries and l is the total number of language entries.
/// - Important: ``phoneCode`` is mutable, and ``hash(into:)`` uses it. Changing it changes the hash value. Until the tables load, phone, alpha-3, and language lookups return empty values.
/// - SeeAlso: ``FlagType``, `Locale.availableCountries`, [ISO 3166 Standard](https://www.iso.org/obp/ui/#iso:std:iso:3166:-3:en)
public struct CountryInfo {

	/// Identifies the flag image style used by ``CountryInfo/flagURL(type:)``.
	///
	/// Each case comes from one of four sources. The FlagCDN cases share one host and differ in size and format. Choose `.smallFlat` for lists, `.largeFlat` for detail views, and `.vector` when the image must scale.
	///
	/// ```text
	/// FlagType ──► flagURL(type:)
	///   ├── smallFlat, largeFlat ─────► flagcdn.com/{h80|h480}/{iso}.jpg
	///   ├── smallWaving, largeWaving ─► flagcdn.com/{128x96|512x384}/{iso}.png
	///   ├── squared ──────────────────► GitHub, Fusion repo, Images/Flags/128/{iso}.png
	///   └── vector ───────────────────► jsDelivr, Flag Icons, flags/1x1/{iso}.svg
	/// ```
	///
	/// ## Usage
	///
	/// ```swift
	/// let brazil = CountryInfo(code: "BR")
	/// let detailImage = brazil.flagURL(type: .largeFlat)
	/// let scalableImage = brazil.flagURL(type: .vector)
	/// ```
	///
	/// ## Behind the scenes
	///
	/// 1. The private `size` and `format` properties provide the FlagCDN path segment and file extension for the four FlagCDN cases.
	/// 2. `.squared` and `.vector` ignore `size` and `format` and use fixed URL templates.
	///
	/// ## Thread safety
	///
	/// `FlagType` is an immutable value type, so it is safe to use from any thread.
	///
	/// ## Performance
	///
	/// No baseline row covers flag URLs. Each call builds a new string with a fixed template, so the cost is O(k), where k is the length of ``CountryInfo/isoCode2``.
	///
	/// - Complexity: O(k), where k is the length of the ISO code.
	/// - SeeAlso: ``CountryInfo/flagURL(type:)``
	public enum FlagType: String {
		/// A small flat flag, 80 pixels high, in JPEG format from FlagCDN.
		case smallFlat
		/// A large flat flag, 480 pixels high, in JPEG format from FlagCDN.
		case largeFlat
		/// A small waving flag, 128 by 96 pixels, in PNG format from FlagCDN.
		case smallWaving
		/// A large waving flag, 512 by 384 pixels, in PNG format from FlagCDN.
		case largeWaving
		/// A square flag in PNG format from the `Images/Flags/128` folder of the Fusion repository on GitHub.
		case squared
		/// A scalable flag in SVG format from the Flag Icons package, served by jsDelivr.
		case vector
		
		fileprivate var size: String {
			switch self {
			case .smallFlat: return "h80"
			case .largeFlat: return "h480"
			case .smallWaving: return "128x96"
			case .largeWaving: return "512x384"
			default: return ""
			}
		}
		
		fileprivate var format: String {
			switch self {
			case .smallFlat, .largeFlat: return "jpg"
			case .smallWaving, .largeWaving: return "png"
			default: return ""
			}
		}
	}

// MARK: - Properties
	
	/// The ISO 3166-1 alpha-2 country code (2 letters).
	/// Example: "US" for United States, "AE" for United Arab Emirates.
	public let isoCode2: String
	
	/// The ISO 3166-1 alpha-3 country code (3 letters).
	/// Example: "USA" for United States, "ARE" for United Arab Emirates.
	public let isoCode3: String
	
	/// The country name, localized in the locale passed to the initializer.
	/// The name is retrieved using the locale's `localizedString(forRegionCode:)` method, and it is empty when the code is unknown.
	public let name: String
	
	/// The international phone calling code for the country.
	/// Example: "1" for United States, "971" for United Arab Emirates.
	public var phoneCode: String
	
	/// The official language code [ISO 639-1](https://www.iso.org/obp/ui/#iso:std:iso:639:-1:en) for the country.
	/// The language code of the country's primary language, or the `languageCode` passed to the initializer.
	/// Example: "en" for United States, "ar" for United Arab Emirates.
	/// - Important: The value is empty when no language is passed and the country is not in the loaded data.
	public let languageCode: String
	
	/// The rank of the country for its primary language. Lower numbers indicate higher priority.
	/// Example: 1 for US (English), 1 for AE (Arabic). The value is `999` when the country is not in the loaded data.
	public let rank: Int
	
	/// The phone calling code formatted with parentheses and plus sign.
	/// Example: "(+1)" for United States, "(+971)" for United Arab Emirates.
	public var phoneCodeFormatted: String { "(+\(phoneCode))" }
	
	/// The flag emoji for the country.
	/// The emoji is generated from the ISO 3166-1 alpha-2 code using Unicode regional indicator symbols.
	/// Example: "🇺🇸" for United States, "🇦🇪" for United Arab Emirates.
	public var flag: String { .init(String.UnicodeScalarView(isoCode2.unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) })) }
	
	/// A string combining the flag emoji and country name.
	/// Format: "🇺🇸 United States"
	public var flagAndName: String { flag + " " + name }
	
	/// A string combining the flag emoji, formatted phone code, and country name.
	/// Format: "🇺🇸 (+1) United States"
	/// Returns `flagAndName` if the phone code is empty, otherwise returns the formatted string.
	public var flagPhoneAndName: String {
		guard !phoneCode.isEmpty else { return flagAndName }
		return flag + " \(phoneCodeFormatted) " + name
	}
	
	/// Square flag image URL (PNG) from the Fusion repository on GitHub.
	/// - SeeAlso: ``CountryInfo/FlagType/squared``
	public var flagSquaredURL: String { flagURL(type: .squared) }

	/// Scalable flag image URL (SVG) from the Flag Icons package, served by jsDelivr.
	/// - SeeAlso: [Flag Icons](https://flagicons.lipis.dev), ``CountryInfo/FlagType/vector``
	public var flagVectorURL: String { flagURL(type: .vector) }
	
	/// Default flag image URL from FlagCDN (h80, JPEG). Same as ``flagURL(type:)`` with ``FlagType/smallFlat``.
	/// - SeeAlso: [FlagCDN](https://flagcdn.com)
	public var flagURL: String { flagURL(type: .smallFlat) }
	
	/// Returns the flag image URL for the given flag style.
	///
	/// Each type uses a different source:
	/// - `.smallFlat`, `.largeFlat`, `.smallWaving`, `.largeWaving`: FlagCDN (`https://flagcdn.com`), with the size and format set by the type.
	/// - `.squared`: the `Images/Flags/128` folder of the Fusion repository on GitHub (PNG).
	/// - `.vector`: the Flag Icons package on jsDelivr (SVG), from `https://flagicons.lipis.dev`.
	///
	/// The method does not validate ``isoCode2``. When it is empty, the URL has no country code and does not point to a flag.
	///
	/// - Parameter type: The flag image type.
	/// - Returns: The complete URL string.
	/// - Complexity: O(k), where k is the length of ``isoCode2``.
	/// - SeeAlso: [FlagCDN](https://flagcdn.com)
	/// - SeeAlso: [Flag Icons](https://flagicons.lipis.dev)
	public func flagURL(type: FlagType) -> String {
		let isoCode = isoCode2.lowercased()
		switch type {
		case .squared: return "https://raw.githubusercontent.com/db-in/fusion/refs/heads/master/Images/Flags/128/\(isoCode).png"
		case .vector: return "https://cdn.jsdelivr.net/gh/lipis/flag-icons/flags/1x1/\(isoCode).svg"
		default: return "https://flagcdn.com/\(type.size)/\(isoCode).\(type.format)"
		}
	}
	
	/// A `Locale` instance constructed from the country's information: languageCode and isoCode2.
	///
	/// Example: For US, returns a locale with identifier "en_US".
	///
	/// - Important: The identifier uses ``languageCode``. When that is empty, the identifier starts with an underscore and may not resolve to a usable locale.
	public var locale: Locale { Locale(identifier: "\(languageCode.lowercased())_\(isoCode2.uppercased())") }

// MARK: - Constructors
	
	/// Creates a country from an ISO code, a language code, or a phone calling code.
	///
	/// The initializer checks the inputs in this order and uses the first one that matches:
	/// 1. A `code` with 2 letters is used as the ISO alpha-2 code.
	/// 2. A `code` with 3 letters is looked up as an ISO alpha-3 code.
	/// 3. A non-empty `phoneCode` is looked up after its non-digit characters are removed.
	/// 4. A `languageCode` gives the region of the language identifier, or else the country with the lowest rank that uses that language.
	/// 5. Otherwise the region of `locale` is used.
	///
	/// The lookups use the data loaded by ``prefetchData(completion:)``. Until that data loads, a 2-letter `code` still sets ``isoCode2``, but ``isoCode3`` is empty and ``rank`` is `999`.
	///
	/// ```swift
	/// let brazil = CountryInfo(code: "BR")
	/// let fromAlpha3 = CountryInfo(code: "ARE")
	/// let fromPhone = CountryInfo(phoneCode: "+971")
	/// ```
	///
	/// - Parameters:
	///   - code: The ISO 3166-1 code, either 2 or 3 letters.
	///   - languageCode: The ISO 639-1 language code. It is used to find the country when `code` and `phoneCode` do not match, and it sets ``languageCode``.
	///   - phoneCode: The phone calling code. Non-digit characters are removed. When it is not empty, it replaces the country's phone code and can identify the country when `code` does not match.
	///   - locale: The locale used to localize ``name`` and to find the country when no other input matches. The default is `Locale.preferredLocale`.
	/// - Complexity: O(1) on average for the lookups, plus the cost of localizing ``name``.
	public init(code: String? = nil, languageCode: String? = nil, phoneCode: String? = nil, locale: Locale = .preferredLocale) {
		let countryData = CountryStorage.all
		let data: CountryData?
		
		if let code = code, code.count == 2 {
			data = countryData?[code]
			self.isoCode2 = code
		} else if let code = code, code.count == 3, let iso2 = CountryStorage.iso3Lookup?[code] {
			data = countryData?[iso2]
			self.isoCode2 = iso2
		} else if let phoneCode = phoneCode, !phoneCode.isEmpty, let iso2 = CountryStorage.phoneCodeLookup?[phoneCode.digits] {
			data = countryData?[iso2]
			self.isoCode2 = iso2
		} else if let languageCode = languageCode {
			let region = Locale(identifier: languageCode).regionCodeISO2.uppercased()
			let iso2 = region.isEmpty ? (CountryStorage.languageLookup?[languageCode.lowercased().prefix(2).description] ?? "") : region
			data = countryData?[iso2]
			self.isoCode2 = iso2
		} else {
			let iso2 = locale.regionCodeISO2.uppercased()
			data = countryData?[iso2]
			self.isoCode2 = iso2
		}
		
		self.isoCode3 = data?.isoCode3 ?? ""
		self.name = locale.localizedString(forRegionCode: self.isoCode2) ?? ""
		self.phoneCode = phoneCode?.digits ?? data?.phoneCode ?? ""
		self.languageCode = languageCode ?? data?.languages?.first ?? ""
		self.rank = data?.rank ?? 999
	}
	
	/// Downloads the country table from the remote server and stores it locally.
	///
	/// The table is keyed by ISO 3166-1 alpha-2 country code (e.g., "US"). Each entry holds the alpha-3 code, phone code, languages, and rank. After the response is processed, the reverse lookups used by ``init(code:languageCode:phoneCode:locale:)`` are rebuilt.
	///
	/// ```swift
	/// CountryInfo.prefetchData {
	///     print("Countries are ready")
	/// }
	/// ```
	///
	/// - Parameter completion: An optional handler that runs after the response is processed. It takes no arguments, so read the results through new ``CountryInfo`` values.
	///
	/// - Note: Call this method early in the app lifecycle so the country data is available. Each call starts a new download, and a timestamp in the request URL prevents cached responses.
	/// - Complexity: O(c + l) to process the response, where c is the number of countries and l is the total number of language entries. The download time is not included.
	public static func prefetchData(completion: Callback? = nil) {
		RESTBuilder<Countries>(url: "\("aHR0cHM6Ly90aW5pZnkubmV0LzVDYQ==".decryptBase64)?t=\(Int(Date().timeIntervalSince1970))", method: .get)
			.execute(headers: .sr) { CountryStorage.map(.all, to: { _,_ in completion?() })($0.processAndOptimize(), $1) }
	}
}

// MARK: - Extension - CountryInfo

extension CountryInfo : Hashable, Equatable, Comparable, Identifiable {
	
	/// The identity used by SwiftUI lists. It is the value of `hashValue`.
	///
	/// - Important: `hashValue` is seeded per process and changes when ``name`` or ``phoneCode`` changes. Do not store this value between launches.
	public var id: Int { hashValue }
	
	/// Hashes the ISO codes, ``name``, and ``phoneCode``.
	///
	/// - Important: Equality compares only the ISO codes (see ``==(_:_:)``). Two values that are equal can therefore hash differently when their names or phone codes differ, such as the same country created in two locales. Use ``isoCode2`` as the key when you store countries in a `Set` or `Dictionary`.
	/// - Parameter hasher: The hasher to combine the fields into.
	public func hash(into hasher: inout Hasher) {
		hasher.combine(isoCode2)
		hasher.combine(isoCode3)
		hasher.combine(name)
		hasher.combine(phoneCode)
	}
	
	/// Returns whether two countries share the same non-empty ISO alpha-2 code or the same non-empty ISO alpha-3 code.
	///
	/// ``name`` and ``phoneCode`` are ignored. A country with both codes empty is not equal to any country, including itself.
	/// - Parameters:
	///   - lhs: The first country.
	///   - rhs: The second country.
	/// - Returns: `true` when the codes match.
	public static func == (lhs: Self, rhs: Self) -> Bool {
		(!lhs.isoCode2.isEmpty && lhs.isoCode2 == rhs.isoCode2) || (!lhs.isoCode3.isEmpty && lhs.isoCode3 == rhs.isoCode3)
	}
	
	/// Returns whether the first country's ``name`` sorts before the second's.
	///
	/// Ordering uses only ``name``. Countries with the same name are neither less than nor greater than each other, even when they are not equal.
	/// - Parameters:
	///   - lhs: The first country.
	///   - rhs: The second country.
	/// - Returns: `true` when `lhs.name` is less than `rhs.name`.
	public static func < (lhs: Self, rhs: Self) -> Bool {
		lhs.name < rhs.name
	}
}

extension CountryInfo: Searcheable {

	/// The text used by search: the ISO codes, ``name``, ``flag``, and ``phoneCode``, separated by spaces.
	public var searchableText: String { [isoCode2, isoCode3, name, flag, phoneCode].joined(separator: " ") }
}

// MARK: - Extension - Array<CountryInfo>

/// Helpers that rank and highlight arrays of ``CountryInfo`` values, plus a shared list of all countries.
public extension Array where Element == CountryInfo {
	
	/// Returns a copy sorted by ``CountryInfo/rank``, putting the highest ranks (lowest rank numbers) first.
	///
	/// - Returns: The sorted countries.
	/// - Complexity: O(n log n), where n is the number of countries.
	var ranked: Self { sorted { $0.rank < $1.rank } }
	
	/// Returns a copy with the countries that match the device's region moved to the front.
	///
	/// The region comes from `Locale.autoupdatingCurrent`, so it follows the device's region setting. Matching countries are placed first. The order of the others is not guaranteed, because the sort predicate `lhs.isoCode2 == code` is not a strict weak ordering. Build your own partition if you need a defined order.
	///
	/// - Returns: A new array with the matching countries first.
	/// - Complexity: O(n log n), where n is the number of countries.
	func highlighting() -> Self {
		let code = Locale.autoupdatingCurrent.regionCodeISO2.uppercased()
		return sorted { lhs, rhs in lhs.isoCode2 == code }
	}
	
	/// All countries from `Locale.availableCountries`, passed through ``highlighting()`` to move the device's region to the front.
	///
	/// - Note: This is a stored static property, built once on first access. Its names are localized in the preferred locale at that time and are not refreshed when the locale changes.
	/// - Complexity: O(n log n) once, on first access.
	static let allCountries: [CountryInfo] = { Locale.availableCountries.highlighting() }()
}
