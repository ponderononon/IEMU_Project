## Navigation

- 3 Tabs: 
    - Todos -> has a stack
    - RealEstates -> has a stack
    - Camera -> functions as a button to open sheet...done by switching back to the previous tab in the ``AppTabView``
-> Tabs with Icons are defined in ``AppTabs``

``NavigationCoordinator`` is holding the ``selectedPath`` and the two stacks: ``todosPath`` and ``realEstatePath``
-> Routes are defined in the respective enums: ``TodosRoute`` and ``RealEstatesRoute``
-> Views for Each Route are defined in the ``NavigationCoordinator`` as ``view(for:)``

Route-Logic-Functions like ``push``, ``goBack``, ``reset`` or ``replace`` are implemented in ``NavigationCoordinator+Routes``
-> Generic
-> Stack-Specific

The ``NavigationCoordinator`` and its stacks are called in the ``AppTabView`` ``tabRootView``, where for each tab a ``NavigationStack`` is initialized with the coordinator.view stack and a ``navigationDestination`` for pushing new views on the stack
