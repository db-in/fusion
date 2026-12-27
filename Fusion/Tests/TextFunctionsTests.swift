//
//  Created by Diney Bomfim on 5/28/26.
//

import Foundation
import Testing
@testable import Fusion

// MARK: - Type -

@Suite
struct TextFunctionsToStringTests {
	
	@Test
	func toString_WithEnglishUSLocale_ShouldFormatWithCommaGroupingAndDotDecimal() {
		let locale = Locale(identifier: "en_US")
		#expect(1234.567.toString(decimals: 2, locale: locale) == "1,234.56")
	}
	
	@Test
	func toString_WithEnglishGBLocale_ShouldFormatLikeUS() {
		let locale = Locale(identifier: "en_GB")
		#expect(1234.567.toString(decimals: 2, locale: locale) == "1,234.56")
	}
	
	@Test
	func toString_WithItalianLocale_ShouldUseLocaleDefaultGroupingForFourDigits() {
		let locale = Locale(identifier: "it_IT")
		#expect(1234.567.toString(decimals: 2, locale: locale) == "1234,56")
		#expect(1234.567.toString(decimals: 2, locale: locale, groupingSize: 3) == "1.234,56")
	}
	
	@Test
	func toString_WithItalianLocale_ShouldGroupLargeNumbersWithDot() {
		let locale = Locale(identifier: "it_IT")
		#expect(1234567.567.toString(decimals: 2, locale: locale) == "1.234.567,56")
		#expect(1234567.567.toString(decimals: 2, locale: locale, groupingSize: 3) == "1.234.567,56")
	}
	
	@Test
	func toString_WithSpanishLocale_ShouldUseLocaleDefaultGroupingForFourDigits() {
		let locale = Locale(identifier: "es_ES")
		#expect(1234.567.toString(decimals: 2, locale: locale) == "1234,56")
		#expect(1234.567.toString(decimals: 2, locale: locale, groupingSize: 3) == "1.234,56")
	}
	
	@Test
	func toString_WithSpanishLocale_ShouldGroupLargeNumbersWithDot() {
		let locale = Locale(identifier: "es_ES")
		#expect(1234567.567.toString(decimals: 2, locale: locale) == "1.234.567,56")
	}
	
	@Test
	func toString_WithGermanLocale_ShouldUseDotGroupingAndCommaDecimal() {
		let locale = Locale(identifier: "de_DE")
		#expect(1234.567.toString(decimals: 2, locale: locale) == "1.234,56")
	}
	
	@Test
	func toString_WithBrazilianPortugueseLocale_ShouldMatchEuropeanStyle() {
		let locale = Locale(identifier: "pt_BR")
		#expect(1234.567.toString(decimals: 2, locale: locale) == "1.234,56")
	}
	
	@Test
	func toString_WithFrenchLocale_ShouldUseNarrowNoBreakSpaceGrouping() {
		let locale = Locale(identifier: "fr_FR")
		#expect(1234.567.toString(decimals: 2, locale: locale) == "1\u{202F}234,56")
	}
	
	@Test
	func toString_WithNegativeValue_ShouldPreserveSignAndGroup() {
		let locale = Locale(identifier: "en_US")
		#expect((-1234.5 as Double).toString(decimals: 2, locale: locale) == "-1,234.50")
	}
	
// MARK: - No grouping
	
	@Test
	func toString_WithoutGrouping_ForSmallDecimalValues() {
		assertNoGroupingCases([
			.init(value: 42.5, decimals: 2, localeIdentifier: "en_US", expected: "42.50"),
			.init(value: 999.99, decimals: 2, localeIdentifier: "en_US", expected: "999.99"),
			.init(value: 42.5, decimals: 2, localeIdentifier: "it_IT", expected: "42,50"),
			.init(value: 999.99, decimals: 2, localeIdentifier: "it_IT", expected: "999,99"),
			.init(value: 999.99, decimals: 2, localeIdentifier: "es_ES", expected: "999,99"),
			.init(value: 999.99, decimals: 2, localeIdentifier: "de_DE", expected: "999,99"),
			.init(value: 999.99, decimals: 2, localeIdentifier: "fr_FR", expected: "999,99"),
			.init(value: 42.5, decimals: 2, localeIdentifier: "en_US", groupingSize: 3, expected: "42.50"),
			.init(value: 42.5, decimals: 2, localeIdentifier: "it_IT", groupingSize: 3, expected: "42,50"),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForLocaleDefaultFourDigitThreshold() {
		assertNoGroupingCases([
			.init(value: 1234.567, decimals: 2, localeIdentifier: "it_IT", expected: "1234,56"),
			.init(value: 1234.567, decimals: 2, localeIdentifier: "es_ES", expected: "1234,56"),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForIntegerAndZeroFractionDigits() {
		assertNoGroupingCases([
			.init(value: 42, decimals: 0, localeIdentifier: "en_US", expected: "42"),
			.init(value: 99.99, decimals: 0, localeIdentifier: "en_US", expected: "99"),
			.init(value: 9.99, decimals: 0, localeIdentifier: "en_US", expected: "9"),
			.init(value: 99.99, decimals: 0, localeIdentifier: "it_IT", expected: "99"),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForZeroAndSmallNegativeValues() {
		assertNoGroupingCases([
			.init(value: 0, decimals: 2, localeIdentifier: "en_US", expected: "0.00"),
			.init(value: -9.99, decimals: 2, localeIdentifier: "en_US", expected: "-9.99"),
			.init(value: -42.5, decimals: 2, localeIdentifier: "en_US", expected: "-42.50"),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForTrimTrailingZeros() {
		assertNoGroupingCases([
			.init(value: 100, decimals: 2, localeIdentifier: "en_US", trimTrailingZeros: true, expected: "100"),
			.init(value: 100, decimals: 2, localeIdentifier: "de_DE", trimTrailingZeros: true, expected: "100"),
			.init(value: 99.5, decimals: 2, localeIdentifier: "en_US", trimTrailingZeros: true, expected: "99.5"),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForMinimumDecimal() {
		assertNoGroupingCases([
			.init(value: 1.5, decimals: 2, localeIdentifier: "en_US", minimumDecimal: 0, expected: "1.5"),
			.init(value: 0.05, decimals: 2, localeIdentifier: "en_US", minimumDecimal: 0, expected: "0.05"),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForMultiplierBelowGroupingThreshold() {
		assertNoGroupingCases([
			.init(value: 0.5, decimals: 0, localeIdentifier: "en_US", multiplier: 100, expected: "50"),
			.init(value: 0.25, decimals: 0, localeIdentifier: "en_US", multiplier: 100, expected: "25"),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForPercentStyle() {
		assertNoGroupingCases([
			.init(value: 0.1234, decimals: 2, localeIdentifier: "en_US", style: .percent, expected: "0.12%"),
			.init(value: 0.1234, decimals: 2, localeIdentifier: "it_IT", style: .percent, expected: "0,12%"),
			.init(value: 0.5, decimals: 2, localeIdentifier: "en_US", style: .percent, expected: "0.50%"),
			.init(value: 12.34, decimals: 2, localeIdentifier: "en_US", style: .percent, expected: "12.34%"),
		])
	}
	
	@Test
	func toString_WithGrouping_ForPercentStyleOnLargeValues() {
		let locale = Locale(identifier: "en_US")
		#expect(1234.56.toString(decimals: 2, locale: locale, style: .percent) == "1,234.56%")
	}
	
	@Test
	func toString_WithoutGrouping_ForScientificStyle() {
		assertNoGroupingCases([
			.init(value: 999.99, decimals: 2, localeIdentifier: "en_US", style: .scientific, expected: "9.9E2"),
			.init(value: 42.5, decimals: 2, localeIdentifier: "en_US", style: .scientific, expected: "4.2E1"),
			.init(value: 1234.56, decimals: 2, localeIdentifier: "it_IT", style: .scientific, expected: "1,2E3"),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForNoneStyle() {
		assertNoGroupingCases([
			.init(value: 1234.567, decimals: 2, localeIdentifier: "en_US", style: .none, expected: "1234.56"),
			.init(value: 1234.567, decimals: 2, localeIdentifier: "it_IT", style: .none, expected: "1234,56"),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForSpellOutStyle() {
		assertNoGroupingCases([
			.init(value: 42, decimals: 0, localeIdentifier: "en_US", style: .spellOut, expected: "forty-two", omitGroupingAssertion: true),
			.init(value: 999, decimals: 0, localeIdentifier: "en_US", style: .spellOut, expected: "nine hundred ninety-nine", omitGroupingAssertion: true),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForOrdinalStyle() {
		assertNoGroupingCases([
			.init(value: 42, decimals: 0, localeIdentifier: "en_US", style: .ordinal, expected: "42nd", omitGroupingAssertion: true),
			.init(value: 3, decimals: 0, localeIdentifier: "en_US", style: .ordinal, expected: "3rd", omitGroupingAssertion: true),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForSmallCurrencyAmounts() {
		assertNoGroupingCases([
			.init(value: 99.9, decimals: 2, localeIdentifier: "en_US", style: .currency, currencySymbol: "$", expected: "$99.90"),
			.init(value: 99.9, decimals: 2, localeIdentifier: "it_IT", style: .currency, expected: "99,90\u{00A0}€"),
			.init(value: 12.5, decimals: 2, localeIdentifier: "en_US", style: .currency, currencySymbol: "$", expected: "$12.50"),
		])
	}
	
	@Test
	func toString_WithoutGrouping_ForCurrencyAccountingStyle() {
		assertNoGroupingCases([
			.init(value: 99.9, decimals: 2, localeIdentifier: "en_US", style: .currencyAccounting, currencySymbol: "$", expected: "$99.90"),
		])
	}
	
// MARK: - Other formatting
	
	@Test
	func toString_WithRoundingDown_ShouldTruncateInsteadOfRoundUp() {
		let locale = Locale(identifier: "en_US")
		#expect(1.999.toString(decimals: 2, locale: locale) == "1.99")
	}
	
	@Test
	func toString_WithCurrencyStyle_ShouldGroupLargeAmounts() {
		let locale = Locale(identifier: "en_US")
		#expect(1234.56.toString(decimals: 2, locale: locale, style: .currency, currencySymbol: "$") == "$1,234.56")
	}
	
	@Test
	func toString_WithMultiplier_ShouldScaleBeforeFormatting() {
		let locale = Locale(identifier: "en_US")
		#expect(12.34.toString(decimals: 0, locale: locale, multiplier: 100) == "1,234")
	}
	
// MARK: - Normalizing decimals
	
	@Test(arguments: [
		("en_US", "", ""),
		("en_US", "1234", "1234"),
		("en_US", ",", "."),
		("en_US", "1,", "1."),
		("en_US", ",5", ".5"),
		("en_US", "1,5", "1.5"),
		("en_US", "1.5", "1.5"),
		("en_US", "1.234", "1.234"),
		("en_US", "0,125", "0.125"),
		("en_US", "49896,5", "49896.5"),
		("en_US", " 49,896.5\n", "49896.5"),
		("en_US", "1,234", "1234"),
		("en_US", "-1,234", "-1234"),
		("en_US", "1,234,567", "1234567"),
		("en_US", "1,234.50", "1234.50"),
		("en_US", "1.234,50", "1234.50"),
		("en_IN", "1,00,000", "100000"),
		("es_ES", "1.5", "1,5"),
		("es_ES", "1.234", "1234"),
		("es_ES", "1,234", "1,234"),
		("es_ES", "1,234.50", "1234,50"),
		("fr_FR", "1\u{202F}234,5", "1234,5"),
		("fr_FR", "1.5", "1,5"),
	])
	func normalizingDecimals_WithReadableNumber_ShouldUseTheLocaleSeparator(identifier: String, text: String, expected: String) {
		let locale = Locale(identifier: identifier)
		let result = text.normalizingDecimals(locale: locale)
		#expect(result == expected)
		#expect(result?.normalizingDecimals(locale: locale) == expected)
	}
	
	@Test(arguments: ["1.2.3", "1,5.0", "1,5,", "1.234,567,890", "0,000,000"])
	func normalizingDecimals_WithUnreadableNumber_ShouldReturnNil(text: String) {
		#expect(text.normalizingDecimals(locale: Locale(identifier: "en_US")) == nil)
	}
}

// MARK: - Test case

private extension TextFunctionsToStringTests {
	
	struct ToStringCase {
		let value: Double
		let decimals: Int
		let localeIdentifier: String
		var style: NumberFormatter.Style = .decimal
		var groupingSize: Int? = nil
		var multiplier: NSNumber? = 1
		var minimumDecimal: Int? = nil
		var currencySymbol: String? = nil
		var trimTrailingZeros: Bool = false
		let expected: String
		var omitGroupingAssertion: Bool = false
	}
	
	func assertNoGroupingCases(_ cases: [ToStringCase], sourceLocation: SourceLocation = #_sourceLocation) {
		cases.forEach { testCase in
			let locale = Locale(identifier: testCase.localeIdentifier)
			let result = testCase.value.toString(
				decimals: testCase.decimals,
				locale: locale,
				style: testCase.style,
				multiplier: testCase.multiplier,
				minimumDecimal: testCase.minimumDecimal,
				currencySymbol: testCase.currencySymbol,
				trimTrailingZeros: testCase.trimTrailingZeros,
				groupingSize: testCase.groupingSize
			)
			#expect(result == testCase.expected, sourceLocation: sourceLocation)
			guard !testCase.omitGroupingAssertion else { return }
			guard let separator = locale.groupingSeparator, !separator.isEmpty else { return }
			#expect(!result.contains(separator), "Unexpected grouping in \"\(result)\"", sourceLocation: sourceLocation)
		}
	}
}
