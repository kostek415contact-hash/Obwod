# Lokalne AI w protokołach: plan

Stan: **tylko plan, w aplikacji nie ma jeszcze kodu AI.**

## Po co

Szybsze wpisywanie i zmienianie punktów zwykłym zdaniem, bez klikania po
tabeli. Działa bez internetu, na własnym komputerze (później też na telefonie),
i da się je wyłączyć.

## Zasady, których AI nie łamie

1. **Nie wpisuje i nie zmienia wyników pomiarów** (Zs, Riso, R PE, czasy i
   prądy RCD, uziemienia). Pochodzą tylko z miernika albo od mierzącego.
2. **Nie ocenia.** Oceny liczy program z norm, oględziny ocenia człowiek.
3. **Tylko proponuje.** Każda zmiana jest pokazana przed zapisem, zatwierdzana
   i da się ją cofnąć.
4. **Nie cytuje norm z pamięci modelu.** Wymagania bierze z programu.
5. Do modelu trafiają nazwy punktów, pomieszczenia i zabezpieczenia. Nazwisko,
   adres, telefon i dane osób z protokołu nie są mu potrzebne.
6. Bez AI wszystko działa tak samo jak teraz.

## Co ma robić (kolejność)

| Nr | Zadanie | Przykład |
|----|---------|----------|
| 1 | Punkty ze zdania | „w kuchni cztery gniazda B16 i płyta 3-fazowa C16 za RCD 30 mA” |
| 2 | Zmiany wielu punktów | „wszystkie gniazda w salonie na C16” |
| 3 | Łączenie | „połącz fazy L1, L2, L3 obwodu płyty” |
| 4 | Szkic uwag i zaleceń | z ocen, które policzył program; człowiek poprawia |

Poza zakresem: wymyślanie lub uzupełnianie wyników, ocena instalacji,
rozpoznawanie zdjęć.

## Jak to się wepnie

- **Najpierw reguły, potem model.** „Opisz obwody” (`data/describe.dart`)
  zostaje. Model dostaje tylko to, czego reguły nie rozumieją.
- **Model nie rusza protokołu.** Oddaje listę działań w sztywnym formacie
  (dodaj, zmień, połącz). Program ją sprawdza: nieznane pola i pola z wynikami
  pomiarów odrzuca. Potem pokazuje podgląd.
- **Osobny moduł** `lib/modules/assistant` (dane i ekrany rozdzielone, jak w
  reszcie programu). Protokoły nie zależą od silnika.
- **Silnik jak w Miedzy:** llama.cpp. Aplikacja używa tego, który już jest na
  komputerze, a gdy go brak, pobiera go. Odpowiada tylko lokalnie.

## Modele

Aplikacja nie jest przywiązana do jednego modelu. Działa z dowolnym modelem
GGUF, który obsłuży llama.cpp:

- **z dysku:** sama szuka pobranych modeli (katalog Hugging Face, także te z
  Unsloth) i pozwala wskazać plik lub folder,
- **z listy:** można przełączać model bez zmian w protokole,
- **do pobrania:** Bielik (1.5B ok. 1 GB, 4.5B ok. 2,9 GB) tylko dla tych,
  którzy nie mają żadnego modelu.

Kandydaci do próby na komputerze z kartą 8 GB:

| Model | Plik | Uwaga |
|-------|------|-------|
| Qwen3.5-4B-MTP | 2,8 GB | mieści się na karcie |
| granite-4 (mały) | 3,8 GB | mieści się na karcie |
| gemma-4-26B-A4B-it-qat | 13,5 GB | częściowo w RAM |
| Qwen4-35B-A3B | 29,8 GB | częściowo w RAM, zajmuje go bardzo dużo |

Model nie jest częścią aplikacji ani repozytorium. Na telefonie sprawdzą się
tylko małe modele.

## Etapy

0. **Próba bez kodu w aplikacji.** 30 zmyślonych zdań (dodawanie, zmiany,
   łączenie) na każdym kandydacie. Model się nadaje, gdy co najmniej 27 z 30
   daje poprawne działania i żadne nie rusza wyników pomiarów. Mierzymy czas
   odpowiedzi i zajętą pamięć, a na domyślny bierzemy najmniejszy, który
   przejdzie.
1. Format działań i podgląd ze „Zatwierdź” i „Cofnij”, jeszcze bez modelu.
   To od razu przyspiesza zmiany i łączenie.
2. Silnik na Linuksie i Windowsie: włącz/wyłącz, wybór modelu, stan.
3. Dodawanie punktów ze zdania.
4. Zmiany i łączenie zdaniem.
5. Telefon, jeśli próba na małym modelu wypadnie dobrze.
6. Szkic uwag i zaleceń.

Każdy etap najpierw na „Obwód TEST”.

## Do decyzji przed startem

- Na początek tylko komputer, czy od razu też telefon? (proponowane: komputer)
- Czy kolejność zadań 1–4 pasuje?
- Czy polecenia tylko pisane, czy też dyktowane? (proponowane: pisane, a
  dyktowanie klawiaturą telefonu)
