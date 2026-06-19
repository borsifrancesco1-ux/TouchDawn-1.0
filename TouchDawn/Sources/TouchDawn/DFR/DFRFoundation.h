//
//  DFRFoundation.h
//  Dichiarazioni delle funzioni private di DFRFoundation usate per piazzare
//  item nel Control Strip globale della Touch Bar (visibili anche quando in
//  primo piano c'è un'app di terzi).
//
//  ⚠️ API PRIVATA, non documentata. Può cambiare tra versioni di macOS.
//  Non distribuibile su Mac App Store.
//

#ifndef DFRFoundation_h
#define DFRFoundation_h

#import <Foundation/Foundation.h>

// Registra/deregistra la presenza di un item nel Control Strip per un dato
// identifier. Con `present = YES` l'item compare nella striscia di sistema.
extern void DFRElementSetControlStripPresenceForIdentifier(NSString *identifier, BOOL present);

// Mostra/aggiorna una NSTouchBar come "system modal" associata a un identifier.
// Usata per presentare la barra dei controlli a livello di sistema.
extern void DFRSystemModalShowsCloseBoxWhenFrontMost(BOOL show);

// In alcune versioni serve anche per agganciare la touch bar al sistema:
// extern void DFRElementSetControlStripPresenceForIdentifier(...);
// (vedi NSTouchBar+DFRSupport se disponibile su questa versione di macOS)

#endif /* DFRFoundation_h */
