import Foundation

/// Wohin ein Wert aus einem Dokument gehört: in die Laborwerte oder zu den Körperwerten.
public enum ReportTarget: Hashable, Sendable {
    case lab(String), body(BodyKind)
    /// Kennung aus der festen Liste, auch für Apples Modell auf dem iPhone.
    public var key: String {
        switch self { case .lab(let id): "lab." + id; case .body(let kind): "body." + kind.rawValue }
    }
}

/// Wie Werte und Einheiten in Berichten heißen. Verglichen wird ohne Groß und klein, Umlaute und Satzzeichen.
enum ReportNames {
    /// Zusätzlich zu Name und Kürzel aus `LabCatalog`.
    private static let lab: [String: String] = [
        "leukocytes": "Leukocyten,Leukos,Leuko,Leukocytes,White blood cells,White blood cell count,White cell count",
        "erythrocytes": "Erythrocyten,Erys,Ery,Erythrocytes,Red blood cells,Red blood cell count,Red cell count",
        "hemoglobin": "Hemoglobin,Hgb", "hematocrit": "Hematocrit,Hct,Hk", "mcv": "Mean corpuscular volume", "mch": "HbE,Mean corpuscular hemoglobin",
        "mchc": "Mean corpuscular hemoglobin concentration", "rdw": "RDW-CV,EVB,Erythrozytenverteilungsbreite,Red cell distribution width",
        "thrombocytes": "Thrombocyten,Thrombos,Thrombo,Platelets,Platelet count,Thr",
        "lymphocytes": "Lymphocyten,Lymphos,Lymph,Lymphocytes", "neutrophils": "Neutrophile Granulozyten,Neutrophile Granulocyten,Neutrophils,Neutros",
        "monocytes": "Monocyten,Monos,Monocytes", "eosinophils": "Eosinophile Granulozyten,Eosinophile Granulocyten,Eosinophils",
        "basophils": "Basophile Granulozyten,Basophile Granulocyten,Basophils,Basos",
        "glucose": "Glukose nüchtern,Glucose nüchtern,Nüchternglukose,Nüchternglucose,Fasting glucose,Glucose fasting,Nüchtern-Blutzucker,Blutzucker nüchtern",
        "hba1c": "Hämoglobin A1c,Hemoglobin A1c,Glykiertes Hämoglobin,HbA1c DCCT,HbA1c NGSP,A1c", "insulin": "Insulin nüchtern,Fasting insulin",
        "cholesterol": "Cholesterin,Cholesterin gesamt,Gesamt-Cholesterin,Cholesterol,Total cholesterol,Cholesterol total",
        "ldl": "LDL-C,LDL Chol,LDL-Cholesterol,Cholesterin LDL,LDL Cholesterin direkt", "hdl": "HDL-C,HDL Chol,HDL-Cholesterol,Cholesterin HDL",
        "non-hdl": "Non-HDL-Cholesterin,NonHDL Cholesterin,Non-HDL-C,Non-HDL Cholesterol,Nicht-HDL", "triglycerides": "Triglyceride,Triglycerides,Neutralfette,Trigl",
        "apo-b": "Apolipoprotein B-100,Apo B,Apolipoprotein B100", "lp-a-mass": "Lipoprotein (a),Lipoprotein a,Lp a", "lp-a-molar": "Lipoprotein (a),Lipoprotein a,Lp a",
        "alt": "ALAT,Alanin-Aminotransferase,Alanine aminotransferase,SGPT", "ast": "ASAT,Aspartat-Aminotransferase,Aspartate aminotransferase,SGOT",
        "ggt": "GGT,y-GT,g-GT,Gamma-Glutamyltransferase,Gamma-glutamyl transferase", "alp": "ALP,Alk. Phosphatase,AP gesamt,Alkaline phosphatase",
        "bilirubin": "Bilirubin,Bilirubin gesamt,Gesamtbilirubin,Total bilirubin", "total-protein": "Gesamtprotein,Eiweiß gesamt,Protein gesamt,Total protein",
        "ldh": "LD,Lactatdehydrogenase,Lactate dehydrogenase", "ck": "Creatinkinase,Creatine kinase,CK gesamt,CPK",
        "creatinine": "Creatinin,Creatinine,Crea", "egfr": "GFR,GFR geschätzt,Glomeruläre Filtrationsrate,eGFR CKD-EPI,GFR CKD-EPI,Estimated GFR", "cystatin-c": "Cystatin C",
        "urea": "Urea", "uric-acid": "Uric acid,Urat", "sodium": "Sodium", "potassium": "Potassium", "chloride": "Chloride", "calcium": "Calcium,Calcium gesamt",
        "phosphate": "PO4,Phosphat anorganisch,Anorganisches Phosphat,Phosphor,Phosphate,Phosphorus", "iron": "Iron", "transferrin-saturation": "Transferrin-Sättigung,Transferrin saturation,Tf-Sättigung",
        "zinc": "Zinc", "vitamin-b12": "Vit B12,Vit. B 12,Cobalamin", "holo-tc": "Holo-Transcobalamin,HoloTC,Aktives Vitamin B12", "folate": "Folat,Folate,Folic acid,Vitamin B9",
        "vitamin-d": "Vitamin D,Vit D,Vitamin D3,Vitamin D3 25-OH,Vitamin D 25-OH,25-OH-Vitamin D,25-OH-Vitamin D3,25-Hydroxy-Vitamin D,25-Hydroxyvitamin D,25-Hydroxy Vitamin D3,Vitamin D 25-Hydroxy,Calcidiol",
        "homocysteine": "Homocysteine", "crp": "hs-CRP,CRP hochsensitiv,CRP ultrasensitiv,C-reactive protein", "esr": "BKS,BSG 1h,BSG 1 Stunde,Blutsenkung,Blutsenkung 1h,ESR",
        "tsh": "TSH basal,Thyreotropin,Thyroid stimulating hormone", "ft3": "Freies Trijodthyronin,T3 frei,Free T3", "ft4": "Freies Thyroxin,T4 frei,Free T4",
        "testosterone": "Testosteron gesamt,Testosterone,Total testosterone", "estradiol": "Estradiol,17-beta-Estradiol,17-beta-Östradiol", "cortisol": "Cortisol",
    ]
    private static let body: [BodyKind: String] = [
        .weight: "Gewicht,Körpergewicht,Aktuelles Gewicht,Weight,Body weight,Current weight",
        .bodyFat: "Körperfett,Fett %,Fat %,Körperfettanteil,Fettanteil,Prozentualer Körperfettanteil,Prozentuales Körperfett,KFA,Body fat,Body fat percentage,Percent body fat,PBF",
        .leanMass: "Magermasse,Fettfreie Masse,Fettfreie Körpermasse,FFM,Lean mass,Lean body mass,Fat free mass,LBM",
        .muscleMass: "Muskelmasse,Skelettmuskelmasse,SMM,Muscle mass,Skeletal muscle mass", .bodyWater: "Körperwasser,Gesamtkörperwasser,Körperwasseranteil,TBW,Body water,Total body water",
        .boneMass: "Knochenmasse,Bone mass", .visceralFat: "Viszeralfett,Viszerales Fett,Viszeralfettlevel,Viszeralfettstufe,Viszerale Fettfläche,Viszeralfettfläche,Visceral fat,Visceral fat level,Visceral fat area,VFA",
        .waist: "Bauchumfang,Taillenumfang,Taille,Waist,Waist circumference", .bmi: "BMI,Body-Mass-Index,Body mass index",
        .ffmi: "FFMI,Fettfreie-Masse-Index,Fettfreier Masse-Index,Fat free mass index", .muscleProtein: "Muskelprotein,Muscle protein",
        .basalRate: "Grundumsatz,Ruheumsatz,Kalorischer Grundumsatz,BMR,RMR,Basal metabolic rate,Resting metabolic rate",
        .bloodPressure: "Blutdruck,RR,Blood pressure", .bloodGlucose: "Blutzucker,Blutzuckerwert,Blood glucose,Blood sugar",
    ]
    /// Ohne Zusatz bleibt offen, ob nüchtern gemessen wurde.
    private static let open: [(names: String, targets: [ReportTarget])] = [
        ("Glukose,Glucose", [.lab("glucose"), .lab("glucose-random")]),
        ("Glukose nicht nüchtern,Glucose nicht nüchtern,Gelegenheitsglukose,Random glucose", [.lab("glucose-random")]),
    ]

    /// Zusätze, die am Wert nichts ändern: Material, Verfahren, Formel.
    static let filler: Set<String> = Set("i im in s p se pl hp eb vb serum plasma blut vollblut edta venos kapillar hplc ifcc gesamt total berechnet calc calculated nach friedewald martin hopkins quantitativ quant enzymatisch photometrisch jaffe ckd epi ckdepi 2009 2021 clia eclia cmia elisa ise ecl immunturb immunturbidimetrisch turbidimetrisch nephelometrisch kolorimetrisch hexokinase".split(separator: " ").map(String.init))
    /// Heißt fast wie ein bekannter Wert und ist ein anderer. Gilt nie als falsch gelesen und geht nicht an Apples Modell.
    static func isOther(_ name: String) -> Bool {
        name.contains("vldl") || name == "bun" || ["harnstoffn", "harnstoffs", "cortison", "kortison", "125oh", "125dihydroxy"].contains { name.hasPrefix($0) }
    }
    /// Diese Werte hat eine Blutprobe nicht.
    private static let otherSamples: Set<String> = ["harn", "harnstatus", "harnsediment", "harnanalyse", "stuhl", "stool", "liquor", "speichel", "saliva"]
    /// „i.U.“ zählt nur am Namen eines Werts. In einer Überschrift ist es „Leber u. Niere“ oder „Dr. U. Muster“.
    static func isUrine(_ words: [String], isName: Bool) -> Bool {
        words.contains { otherSamples.contains($0) || $0.hasPrefix("urin") || $0.hasSuffix("urin") || isName && ($0 == "u" || $0 == "su") }
    }
    /// „Material: Serum, Urin“ und „Blut und Urin“ sagen nicht, was darunter steht.
    static func namesBlood(_ words: [String]) -> Bool {
        words.contains { word in !isUrine([word], isName: false) && ["blut", "blood", "serum", "plasma"].contains { word.hasPrefix($0) || word.hasSuffix($0) } }
    }
    private static let bloodWords: [String] = ["blut", "serum", "plasma", "chemie", "hamatologie", "gerinnung", "schilddruse", "vitamin", "hormon", "lipid", "elektrolyt", "enzym", "leber", "blood", "chemistry", "hematology"]
    static func isBloodHeading(_ words: [String]) -> Bool {
        words.contains { word in bloodWords.contains { word.hasPrefix($0) || word.hasSuffix($0) } }
    }

    /// Namen ohne Leer- und Satzzeichen, dahinter alles, was so heißt.
    static func table(own: [LabMarker]) -> [String: [ReportTarget]] {
        var table: [String: [ReportTarget]] = [:]
        func add(_ name: String, _ target: ReportTarget) {
            let key = words(name).joined()
            if !key.isEmpty, table[key]?.contains(target) != true { table[key, default: []].append(target) }
        }
        for marker in LabCatalog.all where marker.id != "glucose-random" {
            // „Glu“ allein sagt nicht, ob nüchtern.
            let names: [String] = [marker.name] + (marker.id == "glucose" ? [] : [marker.short]) + (lab[marker.id] ?? "").split(separator: ",").map(String.init)
            for name in names { add(name, .lab(marker.id)) }
        }
        for (kind, names) in body { for name in names.split(separator: ",") { add(String(name), .body(kind)) } }
        for entry in open { for name in entry.names.split(separator: ",") { for target in entry.targets { add(String(name), target) } } }
        for marker in own { add(marker.name, .lab(marker.id)) }
        return table
    }

    static func fold(_ text: String) -> String {
        var folded = text.lowercased()
        for (from, to) in [("γ", "gamma"), ("α", "alpha"), ("β", "beta"), ("ß", "ss")] { folded = folded.replacingOccurrences(of: from, with: to) }
        folded = folded.folding(options: .diacriticInsensitive, locale: Locale(identifier: "de_DE"))
        // Manche Labore schreiben „Haemoglobin“.
        for (from, to) in [("ae", "a"), ("oe", "o"), ("ue", "u")] { folded = folded.replacingOccurrences(of: from, with: to) }
        return folded
    }

    static func words(_ text: String) -> [String] { fold(text).split { !$0.isLetter && !$0.isNumber }.map(String.init) }

    // MARK: Einheiten

    private static let sameUnit: [String: String] = [
        "k/ul": "tsd/ul", "1000/ul": "tsd/ul", "tausend/ul": "tsd/ul", "10^3/ul": "tsd/ul", "103/ul": "tsd/ul", "10^3/mm^3": "tsd/ul", "gpt/l": "g/l", "giga/l": "g/l", "109/l": "10^9/l",
        "m/ul": "mio/ul", "mill/ul": "mio/ul", "10^6/ul": "mio/ul", "106/ul": "mio/ul", "tpt/l": "t/l", "tera/l": "t/l", "1012/l": "10^12/l",
        "iu/l": "u/l", "ie/l": "u/l", "e/l": "u/l", "uiu/ml": "uu/ml", "uie/ml": "uu/ml", "mie/l": "miu/l", "me/l": "mu/l", "meq/l": "mval/l", "vol%": "%",
        "ml/min": "ml/min/173m2", "ml/min/173": "ml/min/173m2", "ml/min/173m^2": "ml/min/173m2", "ml/min/173qm": "ml/min/173m2", "mm/h": "mm", "mm/1h": "mm", "mm/std": "mm", "mm/1std": "mm", "mm/stunde": "mm",
        "cm^2": "cm2", "qcm": "cm2", "kg/m^2": "kg/m2", "kg/qm": "kg/m2", "level": "stufe", "liter": "l", "mg%": "mg/dl", "fi": "fl", "f1": "fl",
    ]
    /// Laborgeräte schreiben für dieselbe Größe das eine oder das andere.
    static let twins: [String: String] = ["miu/l": "mu/l", "mu/l": "miu/l"]

    /// Schreibweise einer Einheit, unabhängig davon, wie die Texterkennung „µ“ und „l“ gelesen hat.
    static func unitForm(_ text: String) -> String {
        var form = text.lowercased()
        // Das kyrillische н und das griechische μ sehen aus wie µ.
        for (from, to) in [("µ", "u"), ("μ", "u"), ("н", "u"), ("м", "m"), ("¹²", "^12"), ("²", "^2"), ("³", "^3"), ("⁶", "^6"), ("⁹", "^9"), ("×", "x"), ("*", "^"), ("|", "l")] { form = form.replacingOccurrences(of: from, with: to) }
        form.removeAll { $0.isWhitespace || ".,()[]".contains($0) }
        // „mU/!“ ist „mU/l“. Allein ist „!“ eine Auszeichnung und kein Liter.
        if form.count > 1, form.hasSuffix("!") { form = String(form.dropLast()) + "l" }
        if form.hasPrefix("x10") { form.removeFirst() }
        if form.hasPrefix("10e") { form = "10^" + form.dropFirst(3) }
        // „mg/dI“ und „U/1“: Das kleine l wird oft falsch gelesen.
        for (wrong, right) in [("/i", "/l"), ("/1", "/l"), ("/di", "/dl"), ("/d1", "/dl"), ("/mi", "/ml"), ("/m1", "/ml"), ("/ui", "/ul"), ("/u1", "/ul")] where form.hasSuffix(wrong) { form = String(form.dropLast(wrong.count)) + right }
        return sameUnit[form] ?? form
    }

    /// „49/l“ und „4g/l“: So liest die Texterkennung „µg/l“ oft. „4g/l“ kann auch ein Wert sein, das weiß nur, wer die Zeile kennt.
    static func microgram(_ text: String) -> String? {
        let form = unitForm(text)
        guard let start = ["49/", "4g/"].first(where: form.hasPrefix) else { return nil }
        let fixed = "ug/" + form.dropFirst(start.count)
        return ["ug/l", "ug/dl", "ug/ml"].contains(fixed) ? fixed : nil
    }

    private static let perDay = ["kcal/tag", "kcal/d", "kcal/day", "kcal/24h"]

    static func unitForms(own: [LabMarker]) -> Set<String> {
        let names = (LabCatalog.all + own).flatMap(\.units).map(\.name) + BodyKind.allCases.flatMap(\.units)
        return Set(names.map(unitForm)).union(["kg/m2"] + perDay).subtracting([""])
    }

    /// Name der Einheit in Lichtstand. `nil`: So wird dieser Wert hier nicht angegeben.
    static func unit(_ form: String, for target: ReportTarget, own: [LabMarker]) -> String? {
        switch target {
        case .lab(let id):
            let units = marker(id, own: own)?.units.map(\.name) ?? []
            return units.first { unitForm($0) == form } ?? twins[form].flatMap { twin in units.first { unitForm($0) == twin } }
        case .body(.bmi), .body(.ffmi): return form == "kg/m2" ? "" : nil
        case .body(.basalRate): return form == "kcal" || perDay.contains(form) ? "kcal" : nil
        case .body(let kind): return kind.units.first { unitForm($0) == form }
        }
    }

    /// Übliche Größenordnung in der Grundeinheit, wo der Katalog keine hat. Nur für die Frage nach einem verlorenen Komma in einem Dokument:
    /// In `LabMarker.anchor` würde sie auch beim Eintippen Rückfragen zu Einheit und Bereich auslösen.
    static let usual: [String: Double] = ["tsh": 1.5, "insulin": 8, "homocysteine": 10, "cystatin-c": 0.9, "testosterone": 5, "monocytes": 7, "eosinophils": 3, "ferritin": 130]

    static func marker(_ id: String, own: [LabMarker]) -> LabMarker? { LabCatalog.find(id) ?? own.first { $0.id == id } }
}
