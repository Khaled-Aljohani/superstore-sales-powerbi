// =====================================================================
// Superstore Sales – Power Query (M) – ثبّت كل جزء كـ Blank Query بالاسم المكتوب
// ترتيب الإنشاء: p_FilePath → stgSales → DimProduct → DimGeography → DimCustomer → FactSales → DimDate
// في stgSales: ألغِ "Enable load" (تُستخدم كطبقة وسيطة فقط)
// =====================================================================

// ---------------------------------------------------------------------
// [1] p_FilePath  (Parameter: Text, Required) – مثال:
// "C:\Data\train.csv"
// ---------------------------------------------------------------------

// ---------------------------------------------------------------------
// [2] stgSales  (Enable load = OFF)
// ---------------------------------------------------------------------
let
    Source   = Csv.Document(File.Contents(p_FilePath), [Delimiter = ",", Columns = 18, Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),

    // 1) أنواع البيانات: كل شيء يُقرأ نصاً أولاً (التواريخ dd/MM/yyyy والرمز البريدي) ثم نحوّل بشكل صريح
    TypedBase = Table.TransformColumnTypes(Promoted, {
        {"Row ID", Int64.Type}, {"Order ID", type text}, {"Order Date", type text}, {"Ship Date", type text},
        {"Ship Mode", type text}, {"Customer ID", type text}, {"Customer Name", type text}, {"Segment", type text},
        {"Country", type text}, {"City", type text}, {"State", type text}, {"Postal Code", type text},
        {"Region", type text}, {"Product ID", type text}, {"Category", type text}, {"Sub-Category", type text},
        {"Product Name", type text}, {"Sales", type number}}, "en-US"),

    // 2) التواريخ: صيغة dd/MM/yyyy صريحة (لا تعتمد على إعدادات جهاز المستخدم)
    TypedDates = Table.TransformColumns(TypedBase, {
        {"Order Date", each Date.FromText(_, [Format = "dd/MM/yyyy", Culture = "en-US"]), type date},
        {"Ship Date",  each Date.FromText(_, [Format = "dd/MM/yyyy", Culture = "en-US"]), type date}}),

    // 3) Product Name: دمج المسافات المزدوجة في مسافة واحدة (31 صفاً)
    CleanSpaces = (t as nullable text) as nullable text =>
        if t = null then null else Text.Combine(List.Select(Text.Split(Text.Trim(t), " "), each _ <> ""), " "),
    FixName = Table.TransformColumns(TypedDates, {{"Product Name", CleanSpaces, type text}}),

    // 4) Postal Code المفقود (11 صفاً كلها Burlington, Vermont) → 05401
    FixMissingPostal = Table.ReplaceValue(FixName,
        each [Postal Code],
        each let p = [Postal Code] in
             if (p = null or Text.Trim(p) = "") and [City] = "Burlington" and [State] = "Vermont" then "05401" else p,
        Replacer.ReplaceValue, {"Postal Code"}),

    // 5) Postal Code: إعادة الصفر البادئ المفقود (429 صفاً من ولايات نيو إنجلاند/نيوجيرسي مكوّنة من 4 أرقام)
    FixPostalPad = Table.TransformColumns(FixMissingPostal, {
        {"Postal Code", each if _ = null or Text.Trim(_) = "" then null else Text.PadStart(Text.Trim(_), 5, "0"), type text}}),

    // 6) السجل المكرر: صف مطابق تماماً في كل الأعمدة عدا Row ID (يُحذف صف واحد فقط)
    BusinessCols = List.Difference(Table.ColumnNames(FixPostalPad), {"Row ID"}),
    Deduped      = Table.Distinct(FixPostalPad, BusinessCols)
in
    Deduped

// ---------------------------------------------------------------------
// [3] DimProduct
// Product ID وحده ليس مفتاحاً صالحاً: 32 رمزاً مرتبطاً بأكثر من اسم منتج → المفتاح هو (Product ID + Product Name)
// ---------------------------------------------------------------------
let
    Source   = stgSales,
    Selected = Table.SelectColumns(Source, {"Product ID", "Product Name", "Category", "Sub-Category"}),
    Distinct = Table.Distinct(Selected),
    Sorted   = Table.Sort(Distinct, {{"Product ID", Order.Ascending}, {"Product Name", Order.Ascending}}),
    WithKey  = Table.AddIndexColumn(Sorted, "ProductKey", 1, 1, Int64.Type),
    Reorder  = Table.ReorderColumns(WithKey, {"ProductKey", "Product ID", "Product Name", "Category", "Sub-Category"})
in
    Reorder

// ---------------------------------------------------------------------
// [4] DimGeography  (المفتاح الطبيعي: City + State + Postal Code)
// ---------------------------------------------------------------------
let
    Source   = stgSales,
    Selected = Table.SelectColumns(Source, {"Country", "Region", "State", "City", "Postal Code"}),
    Distinct = Table.Distinct(Selected),
    Sorted   = Table.Sort(Distinct, {{"Region", Order.Ascending}, {"State", Order.Ascending}, {"City", Order.Ascending}, {"Postal Code", Order.Ascending}}),
    WithKey  = Table.AddIndexColumn(Sorted, "GeoKey", 1, 1, Int64.Type),
    Reorder  = Table.ReorderColumns(WithKey, {"GeoKey", "Country", "Region", "State", "City", "Postal Code"})
in
    Reorder

// ---------------------------------------------------------------------
// [5] DimCustomer  (Customer ID → اسم واحد وشريحة واحدة – تم التحقق)
// ---------------------------------------------------------------------
let
    Source   = stgSales,
    Selected = Table.SelectColumns(Source, {"Customer ID", "Customer Name", "Segment"}),
    Distinct = Table.Distinct(Selected, {"Customer ID"}),
    Sorted   = Table.Sort(Distinct, {{"Customer ID", Order.Ascending}})
in
    Sorted

// ---------------------------------------------------------------------
// [6] FactSales  (الحبيبة Grain: سطر منتج واحد داخل طلب)
// ---------------------------------------------------------------------
let
    Source  = stgSales,
    JoinP   = Table.NestedJoin(Source, {"Product ID", "Product Name"}, DimProduct, {"Product ID", "Product Name"}, "P", JoinKind.LeftOuter),
    ExpP    = Table.ExpandTableColumn(JoinP, "P", {"ProductKey"}),
    JoinG   = Table.NestedJoin(ExpP, {"City", "State", "Postal Code"}, DimGeography, {"City", "State", "Postal Code"}, "G", JoinKind.LeftOuter),
    ExpG    = Table.ExpandTableColumn(JoinG, "G", {"GeoKey"}),
    Kept    = Table.SelectColumns(ExpG, {"Row ID", "Order ID", "Order Date", "Ship Date", "Ship Mode", "Customer ID", "ProductKey", "GeoKey", "Sales"}),
    AddDays = Table.AddColumn(Kept, "Days to Ship", each Duration.Days([Ship Date] - [Order Date]), Int64.Type),
    Typed   = Table.TransformColumnTypes(AddDays, {{"ProductKey", Int64.Type}, {"GeoKey", Int64.Type}}),

    // فحص سلامة: لا فقدان/تضاعف صفوف بعد الـ Joins ولا مفاتيح فارغة
    Checked =
        if Table.RowCount(Typed) <> Table.RowCount(Source) then error "FactSales: row count changed after joins"
        else if List.Contains(Table.Column(Typed, "ProductKey"), null) or List.Contains(Table.Column(Typed, "GeoKey"), null)
             then error "FactSales: unmatched dimension key"
        else Typed
in
    Checked

// ---------------------------------------------------------------------
// [7] DimDate  (سنوات كاملة من أول سنة إلى آخر سنة في Order Date)
// بعد التحميل: Mark as date table على عمود Date، وSort by: Month Name ← Month Number
// ---------------------------------------------------------------------
let
    StartYear = Date.Year(List.Min(stgSales[Order Date])),
    EndYear   = Date.Year(List.Max(stgSales[Order Date])),
    StartDate = #date(StartYear, 1, 1),
    EndDate   = #date(EndYear, 12, 31),
    Dates     = List.Dates(StartDate, Duration.Days(EndDate - StartDate) + 1, #duration(1, 0, 0, 0)),
    AsTable   = Table.FromList(Dates, Splitter.SplitByNothing(), {"Date"}, null, ExtraValues.Error),
    TypedD    = Table.TransformColumnTypes(AsTable, {{"Date", type date}}),
    AddYear   = Table.AddColumn(TypedD,  "Year",         each Date.Year([Date]),  Int64.Type),
    AddQ      = Table.AddColumn(AddYear, "Quarter",      each "Q" & Text.From(Date.QuarterOfYear([Date])), type text),
    AddMN     = Table.AddColumn(AddQ,    "Month Number", each Date.Month([Date]), Int64.Type),
    AddMName  = Table.AddColumn(AddMN,   "Month Name",   each Date.ToText([Date], [Format = "MMM", Culture = "en-US"]), type text),
    AddYM     = Table.AddColumn(AddMName,"Year-Month",   each Date.ToText([Date], [Format = "yyyy-MM", Culture = "en-US"]), type text)
in
    AddYM
