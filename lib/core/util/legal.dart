/// Dopiski prawne na wydrukach. Po zmianie przepisów poprawiamy tylko tutaj.
library;

/// Naklejka na drzwiczki rozdzielnicy.
List<String> labelNotes({required bool rcd}) => [
  'Uwaga: urządzenie elektryczne pod napięciem. Prace w rozdzielnicy mogą '
      'wykonywać tylko osoby z odpowiednimi kwalifikacjami.',
  'Instalacja elektryczna podlega kontroli okresowej co najmniej raz na 5 lat '
      '(art. 62 ust. 1 pkt 2 ustawy Prawo budowlane).',
  if (rcd)
    'Wyłączniki różnicowoprądowe sprawdzaj przyciskiem TEST co 6 miesięcy lub '
        'częściej, jeśli wymaga tego producent. Gdy nie wyłączą, wezwij '
        'elektryka.',
  'Opis odpowiada stanowi z dnia wydruku. Po każdej zmianie należy go '
      'zaktualizować.',
];

/// Czego dotyczy podpis klienta.
const signatureScope =
    'Podpis potwierdza odbiór protokołu. Nie zmienia wyników pomiarów ani nie '
    'ogranicza praw odbiorcy.';

const quoteSignatureScope =
    'Podpis potwierdza akceptację zakresu prac i cen z tej wyceny. Nie '
    'ogranicza praw klienta.';

/// Informacja dla podpisującego (art. 13 RODO).
String privacyNotice(
  String administrator, [
  String purpose = 'odbioru protokołu',
]) =>
    'Administratorem danych jest ${administrator.isEmpty ? 'wykonawca' : administrator}. '
    'Imię, nazwisko i podpis są przetwarzane w celu udokumentowania $purpose '
    '(art. 6 ust. 1 lit. f RODO) i przechowywane do upływu terminu '
    'przedawnienia roszczeń. Podanie ich jest dobrowolne. Przysługuje prawo '
    'dostępu do danych, ich sprostowania, usunięcia, ograniczenia '
    'przetwarzania, sprzeciwu oraz skargi do Prezesa UODO.';
