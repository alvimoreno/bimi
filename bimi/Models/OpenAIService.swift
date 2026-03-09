import Foundation
import UIKit

// MARK: - OpenAI Vision-backed analysis via secure proxy (no client API key)
final class OpenAIService: ObservableObject {
    static let shared = OpenAIService()
    private init() {}

    // Configure your proxy URL in Info.plist as PROXY_BASE_URL (recommended).
    // Fallbacks: environment var PROXY_BASE_URL, then a hardcoded default.
    private var proxyURLString: String {
        if let fromPlist = Bundle.main.object(forInfoDictionaryKey: "PROXY_BASE_URL") as? String, !fromPlist.isEmpty {
            return fromPlist
        }
        if let fromEnv = ProcessInfo.processInfo.environment["PROXY_BASE_URL"], !fromEnv.isEmpty {
            return fromEnv
        }
        // Fallback: replace with your current production URL if desired
        return "https://diet-trackproxy-7wn5yaujs-alvi-morenos-projects.vercel.app/api/openai-proxy"
    }

    // Optional: if you enabled a shared secret check on your proxy (APP_BEARER).
    private var appBearer: String? {
        if let val = Bundle.main.object(forInfoDictionaryKey: "APP_BEARER") as? String, !val.isEmpty { return val }
        let env = ProcessInfo.processInfo.environment["APP_BEARER"]
        return (env?.isEmpty == false) ? env : nil
    }

    enum APIError: Error, LocalizedError {
        case noContent
        case badResponse(Int, String)
        case decodingFailed(String)
        case truncatedOutput
        case server(String)

        var errorDescription: String? {
            switch self {
            case .noContent: return "No content returned from model."
            case .badResponse(let code, let msg): return "HTTP \(code): \(msg)"
            case .decodingFailed(let msg): return "Model output was not valid JSON. \(msg)"
            case .truncatedOutput: return "Model output was truncated. Please try again."
            case .server(let msg): return "Server error: \(msg)"
            }
        }
    }

  
    /// Stage 1: Quickly identify the meal + main ingredients from the photo.
    /// Very small, fast JSON output, used to immediately show something in the UI.
    func identifyMealQuickly(image: UIImage, comment: String?) async throws -> QuickIdentifyResult {

        let baseURL = proxyURLString
        guard let endpoint = URL(string: baseURL + "/openai-proxy") else {
            throw APIError.server("Invalid PROXY_BASE_URL")
        }

        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let token = appBearer {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let system = ChatMessage(
            role: "system",
            contentString: stage1SystemPrompt(),
            contentParts: nil
        )

        let base64 = image.jpegData(compressionQuality: 0.5)?.base64EncodedString() ?? ""
        let user = ChatMessage(
            role: "user",
            contentString: nil,
            contentParts: [
                .text(stage1UserPrompt(comment: comment)),
                .imageURL(.init(url: "data:image/jpeg;base64,\(base64)"))
            ]
        )

        // 🔁 Use GPT-5 here
        let body = ChatRequest(
            model: "gpt-4o-mini",
            messages: [system, user],
            temperature: 0,
            max_tokens: 400,
            response_format: .jsonObject
        )

        req.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.server("No HTTPURLResponse")
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.badResponse(http.statusCode, msg)
        }

        let decoded: ChatResponse
        do {
            decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        } catch {
            let s = String(data: data, encoding: .utf8) ?? "<binary>"
            throw APIError.decodingFailed("ChatResponse decode failed. Raw: \(s)")
        }

        guard let choice = decoded.choices.first else { throw APIError.noContent }
        if choice.finish_reason == "length" { throw APIError.truncatedOutput }
        guard let text = choice.message.firstText() else { throw APIError.noContent }

        return try parseStage1JSON(text)
    }


    
    // MARK: - Prompts
    // MARK: - Stage 1 prompts

    private func stage1SystemPrompt() -> String {
        return """
        You are a food recognition assistant.
        Your job in this stage is ONLY to quickly identify the type of meal and its main components.

        Return STRICTLY a JSON object with this structure, no explanations or extra text:

        {
          "title": "short human meal name",
          "ingredients": ["ingredient1", "ingredient2", ...]
        }

        Rules:
        - "title" should be short and natural, e.g. "Chicken Caesar salad" or "Avocado toast with egg".
        - "ingredients" should list only the main visible components, 3–12 items, lowercase, no extra notes.
        - DO NOT include any other keys, comments, or prose outside the JSON.
        """
    }

    private func stage1UserPrompt(comment: String?) -> String {
        var base = "Look at this meal photo and answer in JSON: what is this dish and what main ingredients do you see?"
        if let c = comment, !c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            base += " The user note is: \(c)"
        }
        return base
    }

    /// Stage 2:
    /// Given a meal photo, distance to plate, and camera FOV,
    /// list visible food items with confidence and portion sizes.
    /// Uses GPT-5, receives user comment as context.
    func computeItemsConfidenceAndPortions(
        image: UIImage,
        distanceMeters: Double?,
        fovDegrees: Double?,
        comment: String?
    ) async throws -> [Stage2Item] {

        let baseURL = proxyURLString
        guard let endpoint = URL(string: baseURL + "/openai-proxy") else {
            throw APIError.server("Invalid PROXY_BASE_URL")
        }

        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let token = appBearer {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let system = ChatMessage(
            role: "system",
            contentString: stage2SystemPrompt(),
            contentParts: nil
        )

        let base64 = image.jpegData(compressionQuality: 0.5)?.base64EncodedString() ?? ""

        let userText = stage2UserPrompt(
            distanceMeters: distanceMeters,
            fovDegrees: fovDegrees,
            comment: comment
        )

        let user = ChatMessage(
            role: "user",
            contentString: nil,
            contentParts: [
                .text(userText),
                .imageURL(.init(url: "data:image/jpeg;base64,\(base64)"))
            ]
        )

        let body = ChatRequest(
            model: "gpt-4o-mini",
            messages: [system, user],
            temperature: 0,
            max_tokens: 800,
            response_format: .jsonObject
        )

        req.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.server("No HTTPURLResponse")
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.badResponse(http.statusCode, msg)
        }

        let decoded: ChatResponse
        do {
            decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        } catch {
            let s = String(data: data, encoding: .utf8) ?? "<binary>"
            throw APIError.decodingFailed("Stage 2: ChatResponse decode failed. Raw: \(s)")
        }

        guard let choice = decoded.choices.first else { throw APIError.noContent }
        if choice.finish_reason == "length" { throw APIError.truncatedOutput }
        guard let text = choice.message.firstText() else { throw APIError.noContent }

        return try parseStage2JSON(text)
    }

    // MARK: - Stage 2 prompts

    private func stage2SystemPrompt() -> String {
        return """
        You analyze a meal photo and estimate ingredients with confidence and portion sizes.

        Return ONLY this JSON object:

        {
          "items": [
            {
              "name": "string",
              "confidence": 0,
              "portionGrams": 0,
              "alternatives": ["alt1", "alt2", "alt3"]
            }
          ]
        }

        Rules:
        - confidence: integer 0–100.
        - Only include up to 3 alternatives and ONLY when confidence < 50.
        - For confidence >= 50, set alternatives: [] or omit the field.
        - portionGrams: best estimate of grams for that ingredient, or null if impossible.
        - Do not include any extra keys or prose outside JSON.
        """
    }

    private func stage2UserPrompt(
        distanceMeters: Double?,
        fovDegrees: Double?,
        comment: String?
    ) -> String {
        var lines: [String] = []
        lines.append("From this meal photo, list all visible food items with confidence (0–100%) and portion sizes in grams.")
        if let d = distanceMeters {
            lines.append("The camera-to-plate distance is approximately \(String(format: "%.2f", d)) meters.")
        }
        if let fov = fovDegrees {
            lines.append("The camera vertical field-of-view is approximately \(String(format: "%.1f", fov)) degrees.")
        }
        if let c = comment, !c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("User note: \(c)")
        }
        lines.append("Use distance and FOV to refine volume/portion estimates when possible.")

        return lines.joined(separator: "\n")
    }

    /// Stage 3:
    /// Compute macro + micronutrient contents for the current ingredient list.
    /// Uses the same big nutrient schema as before, but input is *text only*:
    /// a list of ingredients with estimated grams from Stage 2, plus user comment.
    func analyzeNutritionFromIngredients(
        items: [Stage2Item],
        comment: String?
    ) async throws -> (NutrientBreakdown, [IngredientBreakdown], EstimationAssumptions?) {

        guard !items.isEmpty else {
            throw APIError.server("No ingredients provided for nutrition analysis.")
        }

        let baseURL = proxyURLString
        guard let endpoint = URL(string: baseURL + "/openai-proxy") else {
            throw APIError.server("Invalid PROXY_BASE_URL")
        }

        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let token = appBearer {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let system = ChatMessage(
            role: "system",
            contentString: stage3SystemPrompt(),
            contentParts: nil
        )

        let user = ChatMessage(
            role: "user",
            contentString: stage3UserPrompt(items: items, comment: comment),
            contentParts: nil
        )

        let body = ChatRequest(
            model: "gpt-4o-mini",
            messages: [system, user],
            temperature: 0,
            max_tokens: 5000,
            response_format: .jsonObject
        )

        req.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.server("No HTTPURLResponse")
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.badResponse(http.statusCode, msg)
        }

        let decoded: ChatResponse
        do {
            decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        } catch {
            let s = String(data: data, encoding: .utf8) ?? "<binary>"
            throw APIError.decodingFailed("Stage 3: ChatResponse decode failed. Raw: \(s)")
        }

        guard let choice = decoded.choices.first else { throw APIError.noContent }
        if choice.finish_reason == "length" { throw APIError.truncatedOutput }
        guard let text = choice.message.firstText() else { throw APIError.noContent }

        // Reuse the existing parser for the big nutrient JSON
        let (totals, ingredientBreakdowns, _, assumptions) = try parseStructuredJSON(text)
        return (totals, ingredientBreakdowns, assumptions)
    }

    // MARK: - Stage 3 prompts

    private func stage3SystemPrompt() -> String {
        return """
        You are a nutrition analysis engine.

        INPUT:
        - A list of ingredients with estimated portion sizes in grams and confidence scores.
        - Optional user comments.

        TASK:
        - Map these ingredients to a realistic cooked meal.
        - Compute total and per-ingredient nutrient contents using this schema:

        {
          "title": "short meal title",
          "totals": {
            "calories": 0,
            "protein": 0, "carbohydrates": 0, "fats": 0,
            "fiber": 0?,
            "choline": 0?,
            "vitamins": {
              "vitaminA": 0?, "vitaminC": 0?, "vitaminD": 0?, "vitaminE": 0?, "vitaminK": 0?,
              "vitaminB1": 0?, "vitaminB2": 0?, "vitaminB3": 0?, "vitaminB5": 0?, "vitaminB6": 0?, "vitaminB7": 0?, "vitaminB9": 0?, "vitaminB12": 0?
            },
            "minerals": {
              "calcium": 0?, "chloride": 0?, "chromium": 0?, "copper": 0?, "fluoride": 0?, "iodine": 0?, "iron": 0?,
              "magnesium": 0?, "manganese": 0?, "molybdenum": 0?, "phosphorus": 0?, "potassium": 0?, "selenium": 0?, "sodium": 0?, "zinc": 0?
            },
            "aminoAcids": {
              "histidine": 0?, "isoleucine": 0?, "leucine": 0?, "lysine": 0?,
              "methionine": 0?, "phenylalanine": 0?, "threonine": 0?, "tryptophan": 0?, "valine": 0?
            },
            "fattyAcids": {
              "omega3_ALA": 0?, "omega3_EPA": 0?, "omega3_DHA": 0?,
              "omega6_LA": 0?, "omega6_AA": 0?,
              "saturated": 0?, "monounsaturated": 0?, "polyunsaturated": 0?
            }
          },
          "items": [
            {
              "name": "ingredient name",
              "quantityGrams": 0?,
              "nutrients": { ...same fields as totals... }
            }
          ],
          "assumptions": {
            "cookingMethods": ["..."]?,
            "addedOils": ["..."]?,
            "spicesHerbs": ["..."]?,
            "saucesDressings": ["..."]?,
            "sidesOrAddOns": ["..."]?,
            "portionEstimation": "string?",
            "otherNotes": ["..."]?
          }
        }

        UNITS:
        - energy: kcal
        - macros, fatty acids, amino acids, fiber: grams
        - vitamins: C/E/B1/B2/B3/B5/B6 in mg; A/D/K/B7/B9/B12 in µg
        - minerals: Ca/Mg/P/K/Na/Cl in mg; others in µg

        RULES:
        - Use realistic cooked food composition (not raw when clearly cooked).
        - Respect given gram amounts, but adjust sensibly when obviously inconsistent.
        - Omit unknown or negligible nutrients instead of guessing wildly.
        - Return ONLY the JSON object, no explanations.
        """
    }

    private func stage3UserPrompt(
        items: [Stage2Item],
        comment: String?
    ) -> String {
        var lines: [String] = []
        lines.append("Analyze the following meal based on these ingredients and portions:")

        lines.append("[")
        for item in items {
            let gramsString: String
            if let g = item.portionGrams {
                gramsString = String(format: "%.1f", g)
            } else {
                gramsString = "null"
            }
            lines.append("""
              { "name": "\(item.name)", "grams": \(gramsString), "confidence": \(item.confidence) },
            """)
        }
        lines.append("]")

        if let c = comment, !c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("User comment: \(c)")
        }

        lines.append("""
        Use the grams as your main basis for quantity. If grams is null, infer a realistic portion from typical plates.
        """)
        return lines.joined(separator: "\n")
    }

    
    // MARK: - JSON parsing (tolerant)

    private func parseStructuredJSON(_ raw: String) throws -> (NutrientBreakdown, [IngredientBreakdown], String, EstimationAssumptions?) {
        let cleaned = stripFences(raw)

        if let payload = try? decodePayload(cleaned) { return mapPayload(payload) }
        if let obj = extractFirstJSONObject(from: cleaned), let payload = try? decodePayload(obj) { return mapPayload(payload) }
        if let idx1 = cleaned.firstIndex(of: "{"), let idx2 = cleaned.lastIndex(of: "}") {
            let slice = String(cleaned[idx1...idx2])
            if let payload = try? decodePayload(slice) { return mapPayload(payload) }
        }
        throw APIError.decodingFailed("Raw: \(raw.prefix(240))…")
    }
    
    // MARK: - Text-only prompts (for advice pages)
    func generateText(system: String? = nil, user: String, maxTokens: Int = 500) async throws -> String {

        let baseURL = proxyURLString
        guard let endpoint = URL(string: baseURL + "/openai-proxy") else {
            throw APIError.server("Invalid PROXY_BASE_URL")
        }

        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let token = appBearer {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        var messages: [ChatMessage] = []
        if let system, !system.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages.append(ChatMessage(role: "system", contentString: system, contentParts: nil))
        }
        messages.append(ChatMessage(role: "user", contentString: user, contentParts: nil))

        let body = ChatRequest(
            model: "gpt-4o-mini",
            messages: messages,
            temperature: 0,
            max_tokens: maxTokens,
            response_format: nil
        )

        req.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.server("No HTTPURLResponse")
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.badResponse(http.statusCode, msg)
        }

        let decoded: ChatResponse
        do {
            decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        } catch {
            let s = String(data: data, encoding: .utf8) ?? "<binary>"
            throw APIError.decodingFailed("ChatResponse decode failed. Raw: \(s)")
        }

        guard let choice = decoded.choices.first else { throw APIError.noContent }
        if choice.finish_reason == "length" { throw APIError.truncatedOutput }
        guard let text = choice.message.firstText() else { throw APIError.noContent }

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    
    
    // MARK: - Stage 1 JSON parsing

    private func parseStage1JSON(_ raw: String) throws -> QuickIdentifyResult {
        let cleaned = stripFences(raw)

        // Try direct decode
        if let result = try? decodeStage1(cleaned) {
            return result
        }

        // Try first JSON object in case of wrapper text
        if let obj = extractFirstJSONObject(from: cleaned),
           let result = try? decodeStage1(obj) {
            return result
        }

        throw APIError.decodingFailed("Stage 1: could not decode JSON. Raw: \(raw.prefix(240))…")
    }

    private func decodeStage1(_ s: String) throws -> QuickIdentifyResult {
        guard let data = s.data(using: .utf8) else {
            throw APIError.noContent
        }
        do {
            let payload = try JSONDecoder().decode(IdentifyWirePayload.self, from: data)
            return QuickIdentifyResult(title: payload.title, ingredients: payload.ingredients)
        } catch {
            throw APIError.decodingFailed("Stage 1 decode error: \(error)")
        }
    }

    // MARK: - Stage 2 JSON parsing

    private func parseStage2JSON(_ raw: String) throws -> [Stage2Item] {
        let cleaned = stripFences(raw)

        if let payload = try? decodeStage2(cleaned) {
            return mapStage2Payload(payload)
        }
        if let obj = extractFirstJSONObject(from: cleaned),
           let payload = try? decodeStage2(obj) {
            return mapStage2Payload(payload)
        }
        throw APIError.decodingFailed("Stage 2: could not decode JSON. Raw: \(raw.prefix(240))…")
    }

    private func decodeStage2(_ s: String) throws -> Stage2WirePayload {
        guard let data = s.data(using: .utf8) else { throw APIError.noContent }
        do {
            return try JSONDecoder().decode(Stage2WirePayload.self, from: data)
        } catch {
            throw APIError.decodingFailed("Stage 2 decode error: \(error)")
        }
    }

    private func mapStage2Payload(_ payload: Stage2WirePayload) -> [Stage2Item] {
        return payload.items.map { w in
            Stage2Item(
                name: w.name,
                confidence: w.confidence,
                portionGrams: w.portionGrams,
                alternatives: w.alternatives ?? []
            )
        }
    }


    private func decodePayload(_ s: String) throws -> WirePayload {
        guard let data = s.data(using: .utf8) else { throw APIError.noContent }
        do { return try JSONDecoder().decode(WirePayload.self, from: data) }
        catch { throw APIError.decodingFailed(String(describing: error)) }
    }

    private func mapPayload(_ payload: WirePayload) -> (NutrientBreakdown, [IngredientBreakdown], String, EstimationAssumptions?) {
        let items: [IngredientBreakdown] = (payload.items ?? []).map {
            IngredientBreakdown(name: $0.name, nutrients: $0.nutrients, quantityGrams: $0.quantityGrams)
        }
        let title = payload.title ?? "Meal"
        return (payload.totals, items, title, payload.assumptions)
    }

    private func stripFences(_ s: String) -> String {
        return s
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractFirstJSONObject(from s: String) -> String? {
        var depth = 0
        var start: String.Index? = nil
        for i in s.indices {
            if s[i] == "{" {
                if depth == 0 { start = i }
                depth += 1
            } else if s[i] == "}" {
                depth -= 1
                if depth == 0, let start = start {
                    return String(s[start...i])
                }
            }
        }
        return nil
    }
}

// MARK: - Wire models

// MARK: - Stage 1: Quick identification result
struct QuickIdentifyResult {
    let title: String
    let ingredients: [String]
}
 
// MARK: - Stage 2: ingredient with confidence + portion
struct Stage2Item: Identifiable, Hashable, Codable {
    let id: UUID
    var name: String
    var confidence: Int          // 0–100
    var portionGrams: Double?    // estimated grams
    var alternatives: [String]   // up to 3 for low-confidence items

    // UI flags (not sent to the model)
    var isLowConfidence: Bool {
        confidence < 75
    }

    var showAlternatives: Bool = false   // toggled by "Not correct?"
    
    init(
        id: UUID = UUID(),
        name: String,
        confidence: Int,
        portionGrams: Double?,
        alternatives: [String]
    ) {
        self.id = id
        self.name = name
        self.confidence = max(0, min(100, confidence))
        self.portionGrams = portionGrams
        self.alternatives = alternatives
    }
}


private struct ChatRequest: Codable {
    let model: String
    let messages: [ChatMessage]
    let temperature: Double?
    let max_tokens: Int?
    let response_format: ResponseFormat?

    struct ResponseFormat: Codable {
        let type: String
        static let jsonObject = ResponseFormat(type: "json_object")
    }
}

private struct ChatResponse: Codable {
    struct Choice: Codable {
        let index: Int
        let message: ChatMessage
        let finish_reason: String?
    }
    let id: String
    let object: String
    let created: Int
    let choices: [Choice]
}

private struct ChatMessage: Codable {
    let role: String
    let contentString: String?
    let contentParts: [ChatMessageContent]?

    init(role: String, contentString: String?, contentParts: [ChatMessageContent]?) {
        self.role = role
        self.contentString = contentString
        self.contentParts = contentParts
    }

    enum CodingKeys: String, CodingKey { case role, content }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.role = try c.decode(String.self, forKey: .role)
        if let s = try? c.decode(String.self, forKey: .content) {
            self.contentString = s
            self.contentParts = nil
        } else if let parts = try? c.decode([ChatMessageContent].self, forKey: .content) {
            self.contentString = nil
            self.contentParts = parts
        } else {
            self.contentString = nil
            self.contentParts = nil
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(role, forKey: .role)
        if let s = contentString {
            try c.encode(s, forKey: .content)
        } else if let parts = contentParts {
            try c.encode(parts, forKey: .content)
        } else {
            try c.encode("", forKey: .content)
        }
    }

    func firstText() -> String? {
        if let s = contentString, !s.isEmpty { return s }
        if let parts = contentParts {
            for p in parts {
                if case .text(let t) = p { return t }
            }
        }
        return nil
    }
}


private enum ChatMessageContent: Codable {
    case text(String)
    case imageURL(ImageURLPart)

    struct ImageURLPart: Codable { let url: String }

    enum CodingKeys: String, CodingKey { case type, text, image_url }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .text(let s):
            try c.encode("text", forKey: .type)
            try c.encode(s, forKey: .text)
        case .imageURL(let p):
            try c.encode("image_url", forKey: .type)
            try c.encode(p, forKey: .image_url)
        }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = try c.decode(String.self, forKey: .type)
        if type == "text" {
            self = .text(try c.decode(String.self, forKey: .text))
        } else {
            self = .imageURL(try c.decode(ImageURLPart.self, forKey: .image_url))
        }
    }
}

// Response payload (the JSON we ask the model to emit)
private struct WirePayload: Decodable {
    let title: String?
    let totals: NutrientBreakdown
    let items: [WireItem]?
    let assumptions: EstimationAssumptions?
}

private struct WireItem: Decodable {
    let name: String
    let quantityGrams: Double?
    let nutrients: NutrientBreakdown
}

// JSON shape for Stage 1 (quick identification)
private struct IdentifyWirePayload: Decodable {
    let title: String
    let ingredients: [String]
}


// MARK: - Wire models for Stage 2

private struct Stage2WirePayload: Decodable {
    let items: [Stage2WireItem]
}

private struct Stage2WireItem: Decodable {
    let name: String
    let confidence: Int
    let portionGrams: Double?
    let alternatives: [String]?
}


