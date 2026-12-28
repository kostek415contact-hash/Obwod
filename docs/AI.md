# AI na własnym komputerze

Program korzysta z [Ollamy](https://ollama.com) uruchomionej na Twoim komputerze.
Opisy i zdjęcia nie wychodzą poza sieć domową i VPN.

## 1. Model

```
ollama pull qwen2.5vl:7b
```

To model z obsługą obrazu, mieści się w karcie z 8 GB pamięci. Plik ma kilka GB.
Można wybrać inny w Ustawieniach.

## 2. Ten sam komputer co program

Nic więcej nie trzeba. W Obwodzie: Ustawienia → AI → „Połącz i zapisz”.

## 3. Telefon

Ollama domyślnie słucha tylko na komputerze, na którym działa. Jeśli działa jako
usługa (systemd):

```
sudo systemctl edit ollama
```

dopisz:

```
[Service]
Environment="OLLAMA_HOST=0.0.0.0"
```

potem:

```
sudo systemctl restart ollama
sudo firewall-cmd --permanent --add-port=11434/tcp
sudo firewall-cmd --reload
```

W telefonie w Ustawieniach → AI wpisz adres komputera, np. `192.168.1.10:11434`.
Adres pokaże `ip -4 addr`.

**Uwaga:** Ollama nie ma haseł. Nie przekierowuj portu 11434 na routerze; spoza
domu łącz się tylko przez VPN.
