#!/usr/bin/env python3
"""Regenerates the XLSX test fixtures in test/fixtures/xlsx/.

Run:  python3 tool/generate_xlsx_fixtures.py   (needs: pip install openpyxl)

The files are committed, so this is only needed when a fixture changes.
openpyxl writes formulas WITHOUT cached results, which is exactly the file
shape that crashed the old Excel package ("Null check operator used on a null value").
"""
import os
import zipfile

from openpyxl import Workbook

OUT = os.path.join(os.path.dirname(__file__), "..", "test", "fixtures", "xlsx")
os.makedirs(OUT, exist_ok=True)


def path(name):
    return os.path.join(OUT, name)


# 1) formulas without cached values + metadata above the header ------------
wb = Workbook()
ws = wb.active
ws.title = "Facture"
ws["A1"], ws["B1"] = "Fournisseur", "Marché Central"
ws["A2"], ws["B2"] = "Facture N°", "FA-2026/12"
ws.append([])
ws.append(["Désignation", "Quantité", "Prix achat", "Prix vente", "Total"])
ws.append(["Lait longue durée", 10, 90, 110, "=B5*C5"])
ws.append(["Huile 5L", 4, 1250.5, 1400, "=B6*C6"])
ws.append(["Sucre", 25, "=D7*0.8", 100, "=B7*C7"])   # cost is itself a formula
ws.append(["Farine", 0, 50, 60, "=B8*C8"])             # quantity 0 -> skipped
ws.append(["", 5, 10, 12, "=B9*C9"])                   # empty name -> skipped
ws.append(["Total", None, None, None, "=SUM(E5:E9)"])  # summary row -> ignored
wb.save(path("formulas_no_cache.xlsx"))

# 2) French / English / Arabic sheets in one workbook ----------------------
wb = Workbook()
fr = wb.active
fr.title = "FR"
fr.append(["Article", "Qté", "PU HT", "Montant"])
fr.append(["Café moulu", 6, 480, 2880])
en = wb.create_sheet("EN")
en.append(["Product", "Qty", "Unit cost", "Amount"])
en.append(["Green tea", 3, "12.5", 37.5])
ar = wb.create_sheet("AR")
ar.append(["اسم الصنف", "الكمية", "سعر الشراء", "سعر البيع", "الإجمالي"])
ar.append(["عصير برتقال", 12, 45, 60, 540])
notes = wb.create_sheet("Notes")
notes.append(["ملاحظات عامة"])
notes.append(["لا توجد بيانات هنا"])
wb.save(path("multilang_sheets.xlsx"))

# 3) purchase vs sale price must never be mixed ----------------------------
wb = Workbook()
ws = wb.active
ws.title = "Achat"
ws.append(["Article", "Prix de vente", "Qté", "Prix d'achat", "TVA %", "Total HT"])
ws.append(["Jus d'orange", 180, 6, 120, 19, 720])
ws.append(["Biscuits", 90, 10, 60, 19, 600])
sales = wb.create_sheet("SalesOnly")
sales.append(["Article", "Qté", "Prix de vente", "Total"])
sales.append(["Jus d'orange", 6, 180, 1080])
sales.append(["Biscuits", 10, 90, 900])
wb.save(path("sale_price_trap.xlsx"))

# 4) numbers stored as text in several locales + a fractional quantity -----
wb = Workbook()
ws = wb.active
ws.title = "Nombres"
ws.append(["Désignation", "Quantité", "Prix achat", "Total"])
ws.append(["Texte FR", "2", "1 250,00", "2 500,00"])
ws.append(["Texte DE", "1", "1.250,00", "1.250,00"])
ws.append(["Texte EN", "3", "1,250.00", "3,750.00"])
ws.append(["Chiffres arabes", "١٠", "٣٥٠٫٥٠", "٣٥٠٥"])
ws.append(["Kilo fractionné", 0.125, 800, 100])
wb.save(path("localized_numbers.xlsx"))

# 5) incomplete / invalid rows ---------------------------------------------
wb = Workbook()
ws = wb.active
ws.title = "Partiel"
ws.append(["Désignation", "Quantité", "Prix achat", "Total"])
ws.append(["Valide A", 2, 10, 20])
ws.append(["Sans quantité", None, 10, 10])
ws.append(["Quantité texte", "abc", 10, 10])
ws.append(["Prix négatif", 1, -5, -5])
ws.append(["Prix vide mais total", 4, None, 100])       # cost derived: 100 / 4
ws.append(["Sans prix ni total", 3, None, None])
ws.append([])
ws.append(["Valide B", 1, 7.25, 7.25])
ws.append(["المجموع", None, None, 999])
ws.append(["TVA 19%", None, None, 100])
wb.save(path("partial_rows.xlsx"))

# 6) hand-made package: inline strings, single-quoted attributes, no sharedStrings
CT = ('<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="xml" ContentType="application/xml"/></Types>')
WB = ("<?xml version='1.0'?><workbook xmlns:r='http://schemas.openxmlformats.org/officeDocument/2006/relationships'>"
      "<sheets><sheet name='Facture &amp; Co' sheetId='1' r:id='rId1'/></sheets></workbook>")
RELS = ("<?xml version='1.0'?><Relationships xmlns='http://schemas.openxmlformats.org/package/2006/relationships'>"
        "<Relationship Id='rId1' Type='worksheet' Target='/xl/worksheets/data.xml'/></Relationships>")
SHEET = ("<?xml version='1.0'?><worksheet><sheetData>"
         "<row r='1'><c r='A1' t='inlineStr'><is><t>Produit</t></is></c><c r='B1' t='inlineStr'><is><t>Qty</t></is></c>"
         "<c r='C1' t='inlineStr'><is><t>Prix achat</t></is></c></row>"
         "<row r='2'><c r='A2' t='inlineStr'><is><r><t>Thé </t></r><r><t>vert</t></r></is></c><c r='B2'><v>5</v></c>"
         "<c r='C2'><f>B2*2</f><v>8.5</v></c></row>"
         "<row r='3'><c r='A3' t='inlineStr'><is><t>Menthe &amp; miel</t></is></c><c r='B3'><v>2</v></c><c r='C3'/></row>"
         "</sheetData></worksheet>")
with zipfile.ZipFile(path("inline_strings_single_quotes.xlsx"), "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("[Content_Types].xml", CT)
    z.writestr("xl/workbook.xml", WB)
    z.writestr("xl/_rels/workbook.xml.rels", RELS)
    z.writestr("xl/worksheets/data.xml", SHEET)   # stored under a custom name, referenced absolutely

# 7) invalid files -----------------------------------------------------------
open(path("not_a_zip.xlsx"), "wb").write("this is plain text, not a workbook".encode())
open(path("old_xls_header.xlsx"), "wb").write(bytes([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]) + b"\x00" * 64)
with zipfile.ZipFile(path("zip_without_workbook.xlsx"), "w") as z:
    z.writestr("hello.txt", "no workbook here")
good = open(path("formulas_no_cache.xlsx"), "rb").read()
open(path("truncated.xlsx"), "wb").write(good[: len(good) // 2])
print("fixtures written to", os.path.abspath(OUT))
