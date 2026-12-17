We are building an app to manage the material inventory for my scouts group.
Anything code related, comments etc should be in English, everything thats user visible should be in German. 
Implement the simplest possible solution for the given prompt without leaving any inconsistencies. 

The Main backend will be a firestore database that stores all items in several different categories: Zelte, Überzelte, Zwischenzelte, Zeltzubehör, Kochutensilien, Hygienematerial, Werkzeuge, Sonstiges and gives the user options to create more categories. In Firestore there will be one document that stores all available categories in an array. Every category gets its own firestore collection for its items. The item data class is defined in firestore.dart.
There are 7 possible states an item can be in: Verfügbar, Persönlich or with one of the 5 agegroups (Bieber, WiWö, GuSp, CaEx, RaRo)
There should be options to add edit and remove items and categories from the inventory. Only users with the Admin or Materialteam permission (stored in their users document) can create categories, delete categories and items, edit or remove categories that are in the essentials array of the categories collection, return all material at once or check out for every agegroup; other users don't see these options. 
Also everyone should be able to check out material for personal use or their own agegroups (assigned only by admins) and return it aswell, both with individual items aswell as with multiple ones at once.
Lastly everyone should be able to write edit and remove damage reports on an item which changes the damage status from one damage state to another, the existence of no damage report gives the state 0:Funktionsfähig, writing a report allows the user to change it to either 1:Beschädigt or 2:Defekt
Every time after youve completed a set of changes that belong together commit it with a relevant message, do this in smaller chunks
Users have one of 3 roles: Standard, Materialteam or Admin, and can belong to several agegroups. A members page lists everyone with their role and agegroups; only admins can change them.
Repository layout: the root only holds README.md (German, with changelog), the folder App Release Builds with release APKs named 81er-material-app-<version>-beta.apk, and the folder code with the whole Flutter project.
