# DeleteCheapestItem Reloaded

## [v1.12.0](https://github.com/sandervspl/DeleteCheapestItemReloaded/tree/v1.12.0) (2026-11-28)
[Full Changelog](https://github.com/sandervspl/DeleteCheapestItemReloaded/compare/v1.11.0...v1.12.0) [Previous Releases](https://github.com/sandervspl/DeleteCheapestItemReloaded/releases)

- Add auction price source selection  
    - Add an Auction price source dropdown with Automatic and one entry per provider  
    - Disable providers that are not installed; a saved choice that is missing falls back to Automatic  
    - Move the provider list into DCI.AuctionProviders and use it for both resolution and price lookup  
    - Reset the resolved provider and cached prices when the source or profile changes  
    - Document auxForever support and the source selection in the README  
    - Add auction source specs for each client  
