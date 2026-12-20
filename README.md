# Automatsko gašenje računara

Program za Windows 10 i 11 traži gašenje računara posle **60 minuta neaktivnosti**. Radi i pre prve prijave u Windows. Posle prijave tajmerom upravljate pomoću ikonice pored sata.

**[Preuzmite instalacioni ZIP](./Automatsko-gasenje.zip?raw=1)** · [Detaljno uputstvo](./Automatsko-gasenje/Uputstvo.txt) · [Izvorni kod](./Automatsko-gasenje/)

## Instalacija i proba

1. Raspakujte ZIP na računaru koji želite da se automatski gasi. Ako već koristite prethodnu verziju, zatvorite je pre nadogradnje.
2. Pokrenite `Proba.cmd`. Sačekajte nekoliko sekundi, pa pomerite miš. Ponovite proveru pritiskom na Shift. Oba puta tajmer treba da se vrati na 30 sekundi. Proba nikada ne gasi računar.
3. Ako koristite AnyDesk ili HopToDesk, proverite miš i tastaturu i preko daljinske veze. Zatvorite probu pre instalacije.
4. Pokrenite `Instaliraj.cmd` i odobrite administratorski zahtev za sistemski zadatak. Ikonica je dostupna odmah. Praćenje pre prijave počinje od sledećeg pokretanja Windowsa.

Za jednokratno pokretanje posle prijave koristite `Ukljuci.cmd`. Za uklanjanje programa i sistemskog zadatka pokrenite `Ukloni.cmd`.

## Kako radi tajmer

**Pre prve prijave** računar može da se ugasi bez upozorenja ako sat vremena ostane na ekranu za prijavu. Windows tada ne prijavljuje uvek pokrete miša i pritiske tastera. Prijava prekida sistemsko odbrojavanje.

**Posle prijave** svaki registrovani unos ponovo pokreće pun sat. U poslednjem minutu pojavljuje se upozorenje. Pokret miša ili pritisak na Shift odlaže gašenje. Desnim klikom na ikonicu pored sata možete prikazati tajmer, pauzirati ili nastaviti odbrojavanje i izaći iz programa.

**Daljinski rad** zahteva da korisnik upravlja istom radnom površinom. Sama otvorena veza, gledanje ekrana i prenos fajlova ne odlažu gašenje. Za duže prenose pauzirajte odbrojavanje. Sačuvajte rad pre nego što ostavite računar bez nadzora.

Program ne budi računar iz stanja spavanja i ne zahteva prinudno zatvaranje aplikacija.

copyright S.Pitulic 2026
